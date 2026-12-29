using Toybox.Application;
using Toybox.Background;
using Toybox.Communications;
using Toybox.Graphics;
using Toybox.Lang;
using Toybox.Notifications;
using Toybox.System;
using Toybox.Test;
using Toybox.Time;
using Toybox.WatchUi;

(:background)
class R53App extends Application.AppBase {
    function initialize() { AppBase.initialize(); }
    function getServiceDelegate() as [System.ServiceDelegate] { return [new NoticeService()]; }
    (:typecheck(disableBackgroundCheck))
    function getInitialView() {
        if (!Background.getPhoneAppMessageEventRegistered()) {
            Background.registerForPhoneAppMessageEvent();
        }
        var view=new TrialView();
        return [view, new TrialInput(view)];
    }
}

(:background)
module Match {
    function notifyDetail(d as Lang.Dictionary){
        var c=d["code"];
        var exact=Match.command(d["action"]);
        var scope=d["scope"].equals("R")?"R53Watch":"R53Watch alt klasörü";
        var text=Match.category(d["category"])+"\nÇalışma bağlamı: "+scope+"\n";
        text+=(exact==null?"Ayrıntıları Mac’te incele":"Tam komut: "+exact);
        text+="\nTam bağlam ve karar Codex’te.";
        Notifications.showNotification("Mac’te incele","Codex · "+c.substring(0,6),{:body=>text});
    }
    function category(c){
        if (c.equals("C")) {return "Kabuk komutu";}
        if (c.equals("P")) {return "Dosya değişikliği";}
        if (c.equals("M")) {return "MCP aracı";}
        return "Diğer izin";
    }
    function live(d,now) {
        if (!(d instanceof Lang.Dictionary) || d.size()!=6 ||
            !(d["v"] instanceof Lang.Number) || d["v"]!=14 ||
            !(d["kind"] instanceof Lang.String) || !d["kind"].equals("permission") ||
            !(d["expires"] instanceof Lang.Number) || d["expires"]<=now || d["expires"]>now+25 ||
            !(d["action"] instanceof Lang.String) || !(d["action"].equals("2") || d["action"].equals("6") || d["action"].equals("7") || d["action"].equals("8") || d["action"].equals("9") || d["action"].equals("A")) ||
            !(d["id"] instanceof Lang.String) || d["id"].length()!=32 ||
            d["id"].equals("00000000000000000000000000000000") ||
            !(d["code"] instanceof Lang.String) || d["code"].length()!=12) {return false;}
        var hex=d["id"]+d["code"];
        for (var i=0;i<44;i++) {
            if ("0123456789ABCDEF".find(hex.substring(i,i+1))==null) {return false;}
        }
        return true;
    }
    function command(a) {
        if (a.equals("6")) {return "/usr/bin/true";}
        if (a.equals("7")) {return "/usr/bin/uname";}
        if (a.equals("8")) {return "/usr/bin/sw_vers";}
        if (a.equals("9")) {return "/usr/bin/uname -m";}
        if (a.equals("A")) {return "/usr/bin/xcode-select -p";}
        if (a.equals("1")) { return "pwd"; }
        if (a.equals("2")) { return "/bin/pwd"; }
        if (a.equals("3")) { return "git status --short"; }
        if (a.equals("4")) { return "git diff --stat"; }
        if (a.equals("5")) { return "xcodebuild -version"; }
        return null;
    }
    function code(d,now) {
        if (!(d instanceof Lang.Dictionary) || d.size()!=7 || !(d["v"] instanceof Lang.Number) ||
            d["v"]!=12 || !(d["kind"] instanceof Lang.String) || !d["kind"].equals("detail") ||
            !(d["expires"] instanceof Lang.Number) || d["expires"]<=now || d["expires"]>now+25 ||
            !(d["code"] instanceof Lang.String) || d["code"].length()!=12 ||
            !(d["category"] instanceof Lang.String) || !(d["action"] instanceof Lang.String) ||
            !(d["scope"] instanceof Lang.String)) {return null;}
        var c=d["code"];
        var cat=d["category"]; var act=d["action"]; var scope=d["scope"];
        if (!(cat.equals("C")||cat.equals("P")||cat.equals("M")||cat.equals("U")) ||
            !(scope.equals("R")||scope.equals("S")) ||
            !(act.equals("0")||(cat.equals("C")&&command(act)!=null))) {return null;}
        for (var i=0; i<12; i++) {
            if ("0123456789ABCDEF".find(c.substring(i,i+1))==null) {return null;}
        }
        return c;
    }
}
(:background)
class NoticeService extends System.ServiceDelegate {
    var pending=null;
    var sending=false;
    function initialize() {ServiceDelegate.initialize();}
    function selected(msg as Notifications.NotificationMessage) as Void {
        if (sending || pending==null || !System.getDeviceSettings().phoneConnected) {return;}
        var reply=Actions.answer(msg.type,msg.action,msg.data,Time.now().value());
        if ((pending as Lang.Dictionary)["v"]==20) {
            var now=Time.now().value();
            reply=Projects.answer(msg.type,msg.action,msg.data,now);
            if (!Projects.bound(pending,reply,now)) {return;}
        }
        if (reply==null) {return;}
        var r=reply as Lang.Dictionary;
        var expect=pending as Lang.Dictionary;
        if (r["v"]!=expect["v"] || !r["id"].equals(expect["id"]) || r["expires"]!=expect["expires"]) {return;}
        sending=true;
        try {Communications.transmit(r,null,new CardSender());}
        catch(e) {Background.exit(null);}
    }
    function onPhoneAppMessage(msg as Communications.PhoneAppMessage) as Void {
        try {
            var raw=msg.data;
            if (!(raw instanceof Lang.Dictionary)) {Background.exit(null); return;}
            var d=raw as Lang.Dictionary;
            Projects.normalize(d);
            var now=Time.now().value();
            var capability=Projects.capability(d,now);
            if (capability!=null) {
                Communications.transmit(capability,null,new CardSender());
                return;
            }
            if (Projects.valid(d,now)) {
                if (!Projects.post(d)) {Background.exit(null);return;}
                Communications.transmit(Projects.packet(d,"seen"),null,new CardSender());
                return;
            }
            if (Projects.check(d,now) || (d.size()==4 && d["v"]==14 &&
                d["kind"] instanceof Lang.String && d["kind"].equals("check") &&
                d["id"] instanceof Lang.String && d["id"].length()==32 &&
                d["expires"] instanceof Lang.Number && d["expires"]>now && d["expires"]<=now+25)) {
                pending=d;
                Notifications.registerForNotificationMessages(method(:selected));
                if (sending) {return;}
            }
            var c=Match.code(d,Time.now().value());
            if (c!=null) {
                Match.notifyDetail(d);
            } else if (Match.live(d,Time.now().value())) {
                Actions.post(d);
            }
        } catch(e) {System.println("R53 notification unavailable");}
        Background.exit(null);
    }
}
(:test)
function checkMatch(logger) {
    var p={"v"=>12,"kind"=>"detail","code"=>"AB0123456789","expires"=>1025,"category"=>"C","action"=>"3","scope"=>"R"};
    Test.assert(Match.code(p,1000).equals("AB0123456789"));
    p["v"]=9; Test.assert(Match.code(p,1000)==null); p["v"]=12;
    Test.assert(Match.command(p["action"]).equals("git status --short"));
    Test.assert(Match.code(p,1025)==null);
    Test.assert(Match.code(p,999)==null);
    p["category"]="P";
    Test.assert(Match.code(p,1000)==null);
    p["action"]="0";
    Test.assert(Match.code(p,1000)!=null);
    p["code"]="AB012345678X";
    Test.assert(Match.code(p,1000)==null);
    p["code"]="AB0123456789";
    p["decision"]="yes";
    Test.assert(Match.code(p,1000)==null);
    return true;
}
