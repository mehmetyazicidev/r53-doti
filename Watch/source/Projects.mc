using Toybox.Application;
using Toybox.Communications;
using Toybox.Lang;
using Toybox.Notifications;
using Toybox.Test;
using Toybox.Time;

(:background)
module Projects {
    // Garmin transports may deliver integral values as Long. Never truncate.
    function normalize(d) {
        if (!(d instanceof Lang.Dictionary)) {return;}
        var v=d["v"];
        if (v instanceof Lang.Long && v==20l) {d["v"]=20;}
        if (!(d["v"] instanceof Lang.Number) || d["v"]!=20) {return;}
        var t=d["expires"];
        if (t instanceof Lang.Long && t>0l && t<=2147483647l) {d["expires"]=t.toNumber();}
    }
    function probeIssue(d,now) {
        if (!(d instanceof Lang.Dictionary) || d.size()!=4 || !(d["v"] instanceof Lang.Number) || d["v"]!=20 ||
            !(d["kind"] instanceof Lang.String) || !d["kind"].equals("onceProbe")) {return "Paket uyumsuz";}
        if (!hex(d["id"],32)) {return "Kimlik uyumsuz";}
        if (!(d["expires"] instanceof Lang.Number)) {return "Zaman biçimi";}
        if (d["expires"]<=now) {return "Süre doldu";}
        if (d["expires"]>now+12) {return "Saat farkı";}
        return null;
    }
    function hex(s,n) {
        if (!(s instanceof Lang.String) || s.length()!=n) {return false;}
        for (var i=0;i<n;i++) {
            if ("0123456789ABCDEF".find(s.substring(i,i+1))==null) {return false;}
        }
        return true;
    }
    function title(command) {
        if (command.equals("/bin/pwd")) {return "Klasör yolu";}
        if (command.equals("/bin/ls")) {return "Klasör içeriği";}
        if (command.equals("/usr/bin/uname -m")) {return "Mac işlemci türü";}
        if (command.equals("/usr/bin/sw_vers")) {return "macOS sürümü";}
        if (command.equals("/bin/ls -la")) {return "Ayrıntılı liste";}
        if (command.equals("/usr/bin/whoami")) {return "Aktif kullanıcı";}
        if (command.equals("/usr/bin/id")) {return "Kullanıcı kimliği";}
        if (command.equals("/bin/hostname")) {return "Bilgisayar adı";}
        if (command.equals("/bin/date")) {return "Tarih ve saat";}
        if (command.equals("/usr/bin/uptime")) {return "Çalışma süresi";}
        if (command.equals("/bin/df -h")) {return "Disk kullanım özeti";}
        if (command.equals("/usr/bin/git status")) {return "Git durumu";}
        if (command.equals("git status")) {return "Git durumu";}
        if (command.equals("git status --short")) {return "Git kısa durum";}
        if (command.equals("git diff --stat")) {return "Git fark özeti";}
        if (command.equals("git log -n 5 --oneline")) {return "Son 5 git kaydı";}
        if (command.equals("git branch --show-current")) {return "Aktif git dalı";}
        if (command.equals("/usr/bin/xcode-select -p")) {return "Xcode yolu";}
        if (command.equals("xcodebuild -version")) {return "Xcode sürümü";}
        if (command.equals("swift --version")) {return "Swift sürümü";}
        if (command.equals("node -v")) {return "Node sürümü";}
        if (command.equals("npm -v")) {return "npm sürümü";}
        if (command.equals("python3 --version")) {return "Python sürümü";}
        if (command.equals("brew --version")) {return "Homebrew sürümü";}
        if (command.equals("flutter --version")) {return "Flutter sürümü";}
        if (command.equals("system_profiler SPDisplaysDataType")) {return "Ekran bilgisi";}
        return null;
    }
    function reason(command) {
        if (command.equals("/bin/pwd")) {return "Çalışma klasörü yolunu okur.";}
        if (command.equals("/bin/ls")) {return "Klasördeki dosyaları listeler.";}
        if (command.equals("/bin/ls -la")) {return "Gizli dosyalarla listeler.";}
        if (command.equals("/usr/bin/uname -m")) {return "İşlemci mimarisini okur.";}
        if (command.equals("/usr/bin/sw_vers")) {return "macOS sürümünü okur.";}
        if (command.equals("/usr/bin/whoami")) {return "Aktif kullanıcı adını okur.";}
        if (command.equals("/usr/bin/id")) {return "Kullanıcı kimliğini okur.";}
        if (command.equals("/bin/hostname")) {return "Bilgisayar adını okur.";}
        if (command.equals("/bin/date")) {return "Tarih ve saati okur.";}
        if (command.equals("/usr/bin/uptime")) {return "Çalışma süresini okur.";}
        if (command.equals("/bin/df -h")) {return "Disk doluluk özetini okur.";}
        if (command.equals("/usr/bin/git status")) {return "Değişen dosyaları kontrol eder.";}
        if (command.equals("git status")) {return "Değişen dosyaları kontrol eder.";}
        if (command.equals("git status --short")) {return "Kısa git durumunu okur.";}
        if (command.equals("git diff --stat")) {return "Satır bazlı fark özetini okur.";}
        if (command.equals("git log -n 5 --oneline")) {return "Son 5 git kaydını listeler.";}
        if (command.equals("git branch --show-current")) {return "Aktif git dalını okur.";}
        if (command.equals("/usr/bin/xcode-select -p")) {return "Aktif Xcode yolunu okur.";}
        if (command.equals("xcodebuild -version")) {return "Xcode sürümünü okur.";}
        if (command.equals("swift --version")) {return "Swift sürümünü okur.";}
        if (command.equals("node -v")) {return "Node.js sürümünü okur.";}
        if (command.equals("npm -v")) {return "npm sürümünü okur.";}
        if (command.equals("python3 --version")) {return "Python sürümünü okur.";}
        if (command.equals("brew --version")) {return "Homebrew sürümünü okur.";}
        if (command.equals("flutter --version")) {return "Flutter sürümünü okur.";}
        if (command.equals("system_profiler SPDisplaysDataType")) {return "Ekran ve GPU bilgisini okur.";}
        return "Salt okunur sistem sorgusu.";
    }
    function projectName(project) {
        var split=project.find(" · ");
        var name=split!=null && split>0 ? project.substring(0,split) : project;
        return shortLabel(name,17);
    }
    function sourceTag(project) {
        var name=projectName(project);
        if (name.length()>=3 && name.substring(0,3).equals("AG-")) {return "AG · ";}
        if (name.length()>=3 && name.substring(0,3).equals("CX-")) {return "CX · ";}
        return "";
    }
    function displayTitle(d as Lang.Dictionary) {
        return sourceTag(d["project"])+title(d["summary"]);
    }
    function body(d as Lang.Dictionary) {
        var cmd=d["summary"];
        return projectName(d["project"])+" · İstek "+d["code"].substring(0,6)+"\n"+reason(cmd)+"\nKomut: "+cmd+"\nSalt okunur · bir kez";
    }
    function valid(d,now) {
        return d instanceof Lang.Dictionary && d.size()==7 && d["v"]==20 &&
            d["kind"] instanceof Lang.String && d["kind"].equals("project") &&
            hex(d["id"],32) && hex(d["code"],12) &&
            d["expires"] instanceof Lang.Number && d["expires"]>now && d["expires"]<=now+25 &&
            d["project"] instanceof Lang.String && d["project"].length()>0 && d["project"].length()<=28 &&
            d["summary"] instanceof Lang.String && title(d["summary"])!=null;
    }
    function capability(d,now) {
        if (!(d instanceof Lang.Dictionary) || probeIssue(d,now)!=null) {return null;}
        return {"v"=>20,"kind"=>"onceReady","id"=>d["id"],"expires"=>d["expires"]};
    }
    function check(d,now) {
        return d instanceof Lang.Dictionary && d.size()==5 && d["v"]==20 &&
            d["kind"] instanceof Lang.String && d["kind"].equals("projectCheck") &&
            hex(d["id"],32) && hex(d["code"],12) &&
            d["expires"] instanceof Lang.Number && d["expires"]>now && d["expires"]<=now+25;
    }
    function bound(checkPacket,reply,now) {
        if (!check(checkPacket,now) || !(reply instanceof Lang.Dictionary)) {return false;}
        var q=checkPacket as Lang.Dictionary;
        return reply["v"]==20 && q["id"].equals(reply["id"]) && q["code"].equals(reply["code"]) && q["expires"]==reply["expires"];
    }
    function packet(d as Lang.Dictionary,choice) {
        return {"v"=>20,"code"=>d["code"],"kind"=>"projectAnswer","id"=>d["id"],"expires"=>d["expires"],"choice"=>choice};
    }
    function answer(kind,action,d,now) {
        if (kind!=Notifications.NOTIFICATION_MESSAGE_TYPE_SELECTED || !valid(d,now) ||
            !(action instanceof Lang.Number) || (action!=21 && action!=23)) {return null;}
        return packet(d,action==21?"deny":"allowOnce");
    }
    function shortLabel(s,n) {return s.length()<=n?s:s.substring(0,n-1)+"…";}
    function clearOpen(id) {
        var open=Application.Storage.getValue("openProject20");
        if (open instanceof Lang.Dictionary && open["id"]!=null && open["id"].equals(id)) {
            Application.Storage.deleteValue("openProject20");
        }
    }
    function post(d as Lang.Dictionary) {
        var now=Time.now().value();
        if (!valid(d,now)) {return false;}
        var seen=Application.Storage.getValue("project20");
        if (!(seen instanceof Lang.Dictionary)) {seen={};}
        var keys=seen.keys();
        for (var i=0;i<keys.size();i++) {
            if (seen[keys[i]]<=now) {seen.remove(keys[i]);}
        }
        if (seen.hasKey(d["id"]) || seen.size()>=32) {return false;}
        Notifications.showNotification(displayTitle(d),projectName(d["project"])+" · Tek izin",{
            :body=>body(d),:dismissPrevious=>true,
            :data=>d,:actions=>[{:label=>"Reddet",:data=>21},{:label=>"Onayla",:data=>23}]
        });
        seen[d["id"]]=d["expires"];
        Application.Storage.setValue("project20",seen);
        Application.Storage.setValue("openProject20",d);
        return true;
    }
}
(:test)
function checkProject(logger) {
    var d={"v"=>20,"kind"=>"project","id"=>"123456789ABCDEF0123456789ABCDEF0","expires"=>1025,"project"=>"Demo Project","summary"=>"/bin/pwd","code"=>"ABCDEF012345"};
    var probe={"v"=>20,"kind"=>"onceProbe","id"=>d["id"],"expires"=>1012};
    Test.assert(Projects.capability(probe,1000)!=null && Projects.capability(probe,1012)==null);
    Test.assert(Projects.capability(d,1000)==null && !Projects.valid(probe,1000));
    var k=Notifications.NOTIFICATION_MESSAGE_TYPE_SELECTED;
    var q={"v"=>20,"kind"=>"projectCheck","id"=>d["id"],"code"=>d["code"],"expires"=>1025};
    var no=Projects.answer(k,21,d,1000) as Lang.Dictionary;
    var yes=Projects.answer(k,23,d,1000) as Lang.Dictionary;
    Test.assert(no["choice"].equals("deny") && yes["choice"].equals("allowOnce"));
    Test.assert(Projects.bound(q,no,1000) && Projects.bound(q,yes,1000));
    Test.assert(!Projects.bound(q,no,1025));
    q["code"]="000000000000";
    Test.assert(!Projects.bound(q,yes,1000));
    q["code"]=d["code"]; q["id"]="ABCDEF1234567890ABCDEF1234567890";
    Test.assert(!Projects.bound(q,no,1000));
    Test.assert(Projects.answer(k,20,d,1000)==null && Projects.answer(k,1,d,1000)==null);
    Test.assert(Actions.answer(k,1,d,1000)==null);
    Test.assert(Projects.answer(k,23,d,1025)==null);
    Test.assert(Projects.answer(Notifications.NOTIFICATION_MESSAGE_TYPE_DISMISSED,23,d,1000)==null);
    Test.assert(Projects.answer(k,22,d,1000)==null);
    d["project"]="Other"; Test.assert(Projects.valid(d,1000));
    d["v"]=19; Test.assert(!Projects.valid(d,1000)); d["v"]=20;
    d["summary"]="/bin/ls -a"; Test.assert(!Projects.valid(d,1000));
    d["summary"]="/usr/bin/uname -m"; Test.assert(Projects.valid(d,1000));
    d["project"]=""; Test.assert(!Projects.valid(d,1000));
    d["project"]="Demo Project"; d["v"]=18; Test.assert(!Projects.valid(d,1000));
    return true;
}

(:test)
function checkTransport(logger) {
    var d={"v"=>20l,"kind"=>"onceProbe","id"=>"ABCDEF0123456789ABCDEF0123456789","expires"=>1012l};
    Projects.normalize(d);
    Test.assert(Projects.capability(d,1000)!=null);
    Test.assert(Projects.probeIssue(d,999).equals("Saat farkı"));
    Test.assert(Projects.probeIssue(d,1012).equals("Süre doldu"));
    d["expires"]=4294968308l;
    Projects.normalize(d);
    Test.assert(Projects.capability(d,1000)==null);
    d["expires"]=1012;
    d["id"]="invalid";
    Test.assert(Projects.probeIssue(d,1000).equals("Kimlik uyumsuz"));
    d["extra"]=1;
    Test.assert(Projects.probeIssue(d,1000).equals("Paket uyumsuz"));
    return true;
}

(:test)
function checkNoticeCopy(logger) {
    var project="Bisikletli Gezgin · 89ABCDEF";
    Test.assert(Projects.projectName(project).equals("Bisikletli Gezgin"));
    Test.assert(Projects.title("/bin/ls -R")==null);
    var list=[
        "/bin/pwd","/bin/ls","/usr/bin/sw_vers","/usr/bin/uname -m",
        "/bin/ls -la","/usr/bin/whoami","/usr/bin/id","/bin/hostname",
        "/bin/date","/usr/bin/uptime","/bin/df -h",
        "/usr/bin/git status","git status","git status --short",
        "git diff --stat","git log -n 5 --oneline","git branch --show-current",
        "/usr/bin/xcode-select -p","xcodebuild -version","swift --version",
        "node -v","npm -v","python3 --version","brew --version","flutter --version",
        "system_profiler SPDisplaysDataType"
    ];
    for (var i=0;i<list.size();i++) {
        var cmd=list[i];
        var d={"project"=>project,"summary"=>cmd,"code"=>"A12345BCDEF0"};
        Test.assert(Projects.title(cmd).length()<=21);
        Test.assert(Projects.body(d).equals("Bisikletli Gezgin · İstek A12345\n"+Projects.reason(cmd)+"\nKomut: "+cmd+"\nSalt okunur · bir kez"));
    }
    Test.assert(Projects.sourceTag("AG-R53Watch · 12345678").equals("AG · "));
    Test.assert(Projects.sourceTag("CX-R53Watch · 12345678").equals("CX · "));
    Test.assert(Projects.sourceTag("R53Watch · 12345678").equals(""));
    Test.assert(Projects.displayTitle({"project"=>"AG-R53Watch · 12345678","summary"=>"/usr/bin/sw_vers"}).equals("AG · macOS sürümü"));
    Test.assert(Projects.displayTitle({"project"=>"CX-R53Watch · 12345678","summary"=>"/usr/bin/uname -m"}).equals("CX · Mac işlemci türü"));
    return true;
}
