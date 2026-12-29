using Toybox.Application;
using Toybox.Attention;
using Toybox.Communications;
using Toybox.Graphics;
using Toybox.Lang;
using Toybox.Notifications;
using Toybox.System;
using Toybox.Time;
using Toybox.Timer;
using Toybox.WatchUi;

class TrialView extends WatchUi.View {
    var trial=new Trial();
    var cursor=1;
    var status="İstek bekleniyor";
    var linkStatus="Telefon bekleniyor";
    var linkSeq=0;
    var linkTimeout=0;
    var ticker=new Timer.Timer();
    var fromCard=false;
    var remainingTicks=0;
    var cardChoice="";
    // P20 in-app approval card state (animated Doti UI)
    var projectReq as Lang.Dictionary?;
    var projectClosed=false;
    var projectStatus="";
    var projectChoice="";
    // Original Doti mascot animation state
    var frame=0;
    var breath as Lang.Array<Lang.Number> = [0,0,1,1,2,2,1,0];
    var drift as Lang.Array<Lang.Number> = [2,1,0,-2,-3,-2,0,1];
    var sprites as Lang.Array<Graphics.BitmapType>?;

    function initialize(){ View.initialize(); }
    function now(){ return Time.now().value(); }

    function projectActive() {
        return projectReq!=null && !projectClosed && Projects.valid(projectReq,now());
    }

    function openProject(d as Lang.Dictionary, notifySeen) {
        if (!Projects.valid(d,now())) {return false;}
        projectReq=d;
        projectClosed=false;
        projectStatus="";
        projectChoice="";
        cursor=1; // Default highlight: Onayla (right pill)
        if (notifySeen) {
            alertForProject();
            try {Communications.transmit(Projects.packet(d,"seen"),null,new ReadyListener(null,0,false));} catch(e) {}
        }
        WatchUi.requestUpdate();
        return true;
    }

    function loadStoredProject() {
        if (fromCard || projectActive() || trial.active(now())) {return;}
        var open=Application.Storage.getValue("openProject20");
        if (open instanceof Lang.Dictionary) {
            Projects.normalize(open);
            if (Projects.valid(open,now())) {
                openProject(open,false);
            } else {
                Application.Storage.deleteValue("openProject20");
            }
        }
    }

    function onNotification(msg as Notifications.NotificationMessage) as Void {
        if (fromCard || !System.getDeviceSettings().phoneConnected) {return;}
        // Action 24 ("İncele") opens the full animated Doti approval screen.
        if (msg.type==Notifications.NOTIFICATION_MESSAGE_TYPE_SELECTED && msg.action==24 &&
            msg.data instanceof Lang.Dictionary) {
            var pd=msg.data as Lang.Dictionary;
            Projects.normalize(pd);
            if (Projects.valid(pd,now())) {
                openProject(pd,false);
                return;
            }
        }
        var reply=Actions.answer(msg.type,msg.action,msg.data,now());
        if (reply==null) {
            reply=Projects.answer(msg.type,msg.action,msg.data,now());
            if (reply==null || trial.active(now())) {return;}
        }
        var d=msg.data as Lang.Dictionary;
        if (trial.tag!=null && (!trial.tag.equals(d["id"]) || trial.closed)) {return;}
        Projects.clearOpen(d["id"]);
        fromCard=true;
        remainingTicks=28;
        cardChoice=(msg.action==1 || msg.action==23)?"Onay":"Ret";
        trial.tag=d["id"];
        trial.closed=true;
        status="Gönderiliyor";
        try {Communications.transmit(reply,null,new TrialListener(self,trial));}
        catch(e) {sent(trial,false);}
        WatchUi.requestUpdate();
    }

    function onShow(){
        if (sprites==null) {
            sprites=[
                WatchUi.loadResource(Rez.Drawables.Mascot0) as Graphics.BitmapType,
                WatchUi.loadResource(Rez.Drawables.Mascot1) as Graphics.BitmapType,
                WatchUi.loadResource(Rez.Drawables.Mascot2) as Graphics.BitmapType
            ];
        }
        Notifications.registerForNotificationMessages(method(:onNotification));
        Communications.registerForPhoneAppMessages(method(:receive));
        loadStoredProject();
        if (!fromCard && linkSeq==0) {sendLink({"v"=>14,"kind"=>"ready"},false);}
        ticker.start(method(:pulse),250,true);
    }

    function linkDone(seq,probe,ok) {
        if (seq!=linkSeq) {return;}
        linkTimeout=0;
        linkStatus=ok?(probe?"Yanıt iletildi":"Açılış iletildi"):(probe?"Yanıt hatası":"Açılış hatası");
        WatchUi.requestUpdate();
    }

    function sendLink(packet,probe) {
        linkSeq++;
        linkTimeout=24;
        linkStatus=probe?"Sorgu geldi":"Bağlanıyor";
        try {Communications.transmit(packet,null,new ReadyListener(self,linkSeq,probe));}
        catch(e) {linkDone(linkSeq,probe,false);}
        WatchUi.requestUpdate();
    }

    function receive(msg as Communications.PhoneAppMessage) as Void {
        if (fromCard) {return;}
        acceptPacket(msg.data);
    }

    // Attention is available only while the watch app is in the foreground.
    function alertForProject() {
        var settings = System.getDeviceSettings();
        if (settings has :doNotDisturb && settings.doNotDisturb) {return;}
        if (settings.vibrateOn && Attention has :vibrate) {
            try {
                Attention.vibrate([new Attention.VibeProfile(80,250),
                    new Attention.VibeProfile(0,120),new Attention.VibeProfile(80,250)]);
            } catch(e) {System.println("Doti vibration unavailable");}
        }
        if (settings.tonesOn && Attention has :playTone) {
            try {Attention.playTone(Attention.TONE_ALERT_HI);}
            catch(e) {System.println("Doti tone unavailable");}
        }
    }

    function acceptPacket(d){
        if (!(d instanceof Lang.Dictionary)) {return;}
        Projects.normalize(d);
        if (d["kind"] instanceof Lang.String && d["kind"].equals("onceProbe")) {
            var issue=Projects.probeIssue(d,now());
            if (issue!=null) {
                linkSeq++;linkTimeout=0;linkStatus=issue;
                WatchUi.requestUpdate();return;
            }
        }
        var capability=Projects.capability(d,now());
        if (capability!=null) {
            sendLink(capability,true);
            return;
        }
        if (Projects.valid(d,now()) && !trial.active(now())) {
            // Foreground arrival: show the rich animated Doti approval screen directly.
            var seen=Application.Storage.getValue("project20");
            if (!(seen instanceof Lang.Dictionary)) {seen={};}
            if (seen.hasKey(d["id"]) || seen.size()>=32) {return;}
            seen[d["id"]]=d["expires"];
            Application.Storage.setValue("project20",seen);
            Application.Storage.setValue("openProject20",d);
            openProject(d,true);
            return;
        }
        if (!Match.live(d,now())) {return;}
        if (!System.getDeviceSettings().phoneConnected || trial.active(now())) {return;}
        var next=new Trial();
        if (next.begin(d,now()) && !next.tag.equals(trial.tag)) {
            trial=next;
            status="İstek bekleniyor";
            cursor=1;
            WatchUi.requestUpdate();
        }
    }

    function projectSent(id,ok) {
        if (projectReq==null || !projectReq["id"].equals(id)) {return;}
        projectStatus=ok?"Mac’e iletildi":"Gönderilemedi";
        remainingTicks=ok?8:12;
        WatchUi.requestUpdate();
    }

    function sent(t,ok) {
        if (trial!=t) {return;}
        if (fromCard) {
            status=ok?"İletildi":"Gönderilemedi";
            remainingTicks=ok?4:8;
        } else {
            status=ok?"Mac’ten kontrol et":"Gönderilemedi";
        }
        WatchUi.requestUpdate();
    }

    function onHide(){
        Notifications.registerForNotificationMessages(null);
        Communications.registerForPhoneAppMessages(null);
        ticker.stop();
        sprites=null;
        if (trial.tag!=null) {trial.closed=true; status="İstek kapandı";}
    }

    function pulse() as Void {
        frame=(frame+1)%32;
        if (linkTimeout>0) {
            linkTimeout--;
            if (linkTimeout==0) {linkStatus="Yanıt gecikti";}
        }
        if (fromCard || (projectReq!=null && projectClosed)) {
            remainingTicks-=1;
            if (remainingTicks<=0) {System.exit();}
            WatchUi.requestUpdate();
            return;
        }
        if (projectReq!=null && !projectClosed) {
            if (!System.getDeviceSettings().phoneConnected) {
                projectClosed=true; projectStatus="Bağlantı kesildi"; remainingTicks=8;
            } else if (!Projects.valid(projectReq,now())) {
                Projects.clearOpen(projectReq["id"]);
                projectClosed=true; projectStatus="Süre doldu"; remainingTicks=8;
            }
        }
        if (trial.tag!=null && !trial.closed) {
            if (!System.getDeviceSettings().phoneConnected) {trial.closed=true; status="Bağlantı kesildi";}
            else if (!trial.active(now())) {status="Süre doldu";}
        }
        WatchUi.requestUpdate();
    }

    function chooseProject(allow) {
        if (projectReq==null || projectClosed || !Projects.valid(projectReq,now())) {return;}
        var d=projectReq as Lang.Dictionary;
        var id=d["id"];
        projectClosed=true;
        projectChoice=allow?"Onay":"Ret";
        projectStatus="Gönderiliyor";
        Projects.clearOpen(id);
        var reply=Projects.packet(d,allow?"allowOnce":"deny");
        if (System.getDeviceSettings().phoneConnected) {
            try {Communications.transmit(reply,null,new ProjectListener(self,id));}
            catch(e) {projectSent(id,false);}
        } else {
            projectSent(id,false);
        }
        WatchUi.requestUpdate();
    }

    function select(slot){
        if (projectActive()) {
            chooseProject(slot==1);
            return;
        }
        if (trial.active(now())) {
            if (!trial.review) {
                trial.choose(slot==0,now());
                cursor=slot;
            } else if (slot==(trial.yes?0:1)) {
                trial.review=false; cursor=1;
            } else {
                var reply=trial.finish(now());
                if (reply!=null && System.getDeviceSettings().phoneConnected) {
                    status="Gönderiliyor";
                    try { Communications.transmit(reply,null,new TrialListener(self,trial)); }
                    catch(e) { sent(trial,false); }
                } else {status="Gönderilemedi";}
            }
            WatchUi.requestUpdate();
            return;
        }
        // Idle screen: slot 0 = Çık, slot 1 = Yenile (re-send ready probe)
        if (slot==0) {System.exit();}
        else {sendLink({"v"=>14,"kind"=>"ready"},false);}
    }

    function ink(dc,rgb) { dc.setColor(rgb,Graphics.COLOR_TRANSPARENT); }

    function label(dc,y,text,color){
        ink(dc,color);
        dc.drawText(227,y,Graphics.FONT_XTINY,text,Graphics.TEXT_JUSTIFY_CENTER);
    }

    function mascot(dc,statusColor,cyBase) {
        if (sprites==null) {return;}
        var step=frame%8;
        var cy=cyBase+drift[step];
        ink(dc,0x111927); dc.fillEllipse(227,cyBase+52,29,4);
        dc.drawBitmap(163,cy-56,sprites[breath[step]]);
        ink(dc,0x202334);
        if (frame==30) {
            dc.fillRoundedRectangle(210,cy+3,10,2,1);
            dc.fillRoundedRectangle(234,cy+3,10,2,1);
        } else {
            dc.fillEllipse(215,cy+2,5,8);
            dc.fillEllipse(239,cy+2,5,8);
        }
        ink(dc,0x151D2B); dc.fillCircle(286,cyBase-32,9);
        ink(dc,statusColor); dc.fillCircle(286,cyBase-32,5);
    }

    function pill(dc,slot,text,bg,fg) {
        var x=slot==0?82:235;
        var y=318;
        ink(dc,bg); dc.fillRoundedRectangle(x,y,137,52,20);
        if (cursor==slot) {
            ink(dc,0xF9CB76);
            dc.setPenWidth(3); dc.drawRoundedRectangle(x+2,y+2,133,48,18); dc.setPenWidth(1);
        }
        ink(dc,fg);
        dc.drawText(x+68,y+26,Graphics.FONT_XTINY,text,Graphics.TEXT_JUSTIFY_CENTER|Graphics.TEXT_JUSTIFY_VCENTER);
    }

    function button(dc,slot,text,color){
        var y=171+slot*85;
        ink(dc,color);
        if (cursor==slot) {dc.fillRoundedRectangle(80,y,294,72,30);}
        else {dc.drawRoundedRectangle(80,y,294,72,30);}
        label(dc,y+36-dc.getFontHeight(Graphics.FONT_XTINY)/2,text,cursor==slot?Graphics.COLOR_BLACK:color);
    }

    function onUpdate(dc){
        dc.setColor(Graphics.COLOR_WHITE,Graphics.COLOR_BLACK); dc.clear();
        if (dc has :setAntiAlias) {dc.setAntiAlias(true);}

        if (fromCard) {
            var okColor=cardChoice.equals("Onay")?0x57F2CD:0xFF9289;
            mascot(dc,okColor,155);
            label(dc,240,cardChoice,okColor);
            label(dc,282,status,Graphics.COLOR_WHITE);
            return;
        }

        // Rich animated P20 in-app approval screen
        if (projectReq!=null) {
            var d=projectReq as Lang.Dictionary;
            var dotColor=projectClosed?(projectChoice.equals("Onay")?0x57F2CD:0xFF9289):0xF9CB76;
            var left=d["expires"]-now();
            if (left<0) {left=0;}
            label(dc,38,projectClosed?"R53 / DOTI":("R53 / DOTI · "+left.toString()+" sn"),0xA8B1C5);
            mascot(dc,dotColor,118);
            ink(dc,0x101621); dc.fillPolygon([[216,192],[227,181],[238,192]]);
            dc.fillRoundedRectangle(48,191,358,112,22);
            if (projectClosed) {
                label(dc,212,projectChoice.equals("")?"İstek kapandı":(projectChoice+" · "+projectStatus),dotColor);
                label(dc,252,Projects.shortLabel(d["summary"],28),Graphics.COLOR_WHITE);
                label(dc,344,"Kadrana dönülüyor",0xA8B1C5);
            } else {
                label(dc,198,Projects.projectName(d["project"])+" · "+d["code"].substring(0,6),0x57F2CD);
                label(dc,226,Projects.shortLabel(Projects.reason(d["summary"]),30),Graphics.COLOR_WHITE);
                label(dc,254,Projects.shortLabel(d["summary"],30),0xA9BCFF);
                pill(dc,0,"Reddet",0x342024,0xFF9289);
                pill(dc,1,"Onayla",0x57F2CD,0x0A2520);
                label(dc,382,"Salt okunur · bir kez",0xA8B1C5);
            }
            return;
        }

        // Legacy native v14 card (R53Watch)
        if (trial.tag!=null && !trial.closed) {
            if (trial.action!=null) {
                label(dc,44,"R53Watch",0x57F2CD);
                if (trial.action.equals("A")) {
                    label(dc,76,"/usr/bin/xcode-select",Graphics.COLOR_WHITE);
                    label(dc,102,"-p",Graphics.COLOR_WHITE);
                } else {
                    label(dc,84,Match.command(trial.action),Graphics.COLOR_WHITE);
                }
                label(dc,trial.action.equals("A")?134:122,trial.code.substring(0,6)+" · "+(trial.deadline-now()).toString()+" sn",Graphics.COLOR_WHITE);
            } else {
                label(dc,88,"Test "+trial.tag.substring(0,6)+" · "+(trial.deadline-now()).toString()+" sn",Graphics.COLOR_WHITE);
                label(dc,125,trial.review?(trial.yes?"Onay seçildi":"Ret seçildi"):"Örnek istek",Graphics.COLOR_WHITE);
            }
            button(dc,0,trial.review?(trial.yes?"Vazgeç":"Ret gönder"):"Onayla",trial.review?Graphics.COLOR_WHITE:0x57F2CD);
            button(dc,1,trial.review?(trial.yes?"Onay gönder":"Vazgeç"):"Reddet",trial.review?Graphics.COLOR_WHITE:0xFF9289);
            label(dc,344,trial.action!=null?"Sandbox dışı":"Test izin vermez",trial.action!=null?0xFFCE78:0xB8C6DD);
            return;
        }

        // Iconic idle screen with animated Doti cloud mascot
        var readyOk=linkStatus.equals("Açılış iletildi") || linkStatus.equals("Yanıt iletildi");
        label(dc,44,"R53  /  DOTI",0xA8B1C5);
        mascot(dc,readyOk?0x57F2CD:0xA9BCFF,136);
        ink(dc,0x101621); dc.fillPolygon([[216,214],[227,203],[238,214]]);
        dc.fillRoundedRectangle(66,213,322,86,24);
        label(dc,224,"Tek seferlik izin",Graphics.COLOR_WHITE);
        label(dc,258,linkStatus,readyOk?0x57F2CD:0xA9BCFF);
        pill(dc,0,"Çık",0x1D2734,0xF3F6FF);
        pill(dc,1,"Yenile",0x57F2CD,0x0A2520);
        label(dc,382,"DOTI · 1.0.8",0xA8B1C5);
    }
}

class TrialInput extends WatchUi.InputDelegate {
    var view;
    function initialize(v){InputDelegate.initialize(); view=v;}
    function onTap(e){
        var xy=e.getCoordinates();
        var x=xy[0]; var y=xy[1];
        if (view.projectActive() || (!view.trial.active(view.now()) && view.projectReq==null)) {
            if (y>=305 && y<=380) {
                if (x>=72 && x<=224) {view.select(0); return true;}
                if (x>=230 && x<=382) {view.select(1); return true;}
            }
            return false;
        }
        if (x<80 || x>=374) {return false;}
        if (y>=171 && y<243) {view.select(0);return true;}
        if (y>=256 && y<328 && view.trial.active(view.now())) {view.select(1);return true;}
        return false;
    }
    function onKey(e){
        var k=e.getKey();
        if (k==WatchUi.KEY_ESC) {
            if (view.trial.review && !view.trial.closed) {view.trial.review=false;view.cursor=1;}
            else {System.exit();}
        } else if (k==WatchUi.KEY_ENTER) {view.select(view.cursor);}
        else if (k==WatchUi.KEY_UP || k==WatchUi.KEY_DOWN) {view.cursor=1-view.cursor;}
        else {return false;}
        WatchUi.requestUpdate(); return true;
    }
}

class TrialListener extends Communications.ConnectionListener {
    var view;
    var trial;
    function initialize(v,t){ConnectionListener.initialize();view=v;trial=t;}
    function onComplete() as Void {view.sent(trial,true);}
    function onError() as Void {view.sent(trial,false);}
}

class ProjectListener extends Communications.ConnectionListener {
    var view;
    var id;
    function initialize(v,i){ConnectionListener.initialize();view=v;id=i;}
    function onComplete() as Void {view.projectSent(id,true);}
    function onError() as Void {view.projectSent(id,false);}
}

class ReadyListener extends Communications.ConnectionListener {
    var view;
    var seq;
    var probe;
    function initialize(v,s,p){ConnectionListener.initialize();view=v;seq=s;probe=p;}
    function onComplete() as Void {if(view!=null){view.linkDone(seq,probe,true);}}
    function onError() as Void {if(view!=null){view.linkDone(seq,probe,false);}}
}
