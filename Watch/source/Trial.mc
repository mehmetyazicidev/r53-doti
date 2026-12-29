using Toybox.Lang;
using Toybox.Test;

// Separate wire types for local trials and live requests.
class Trial {
    var action=null;
    var code=null;
    var tag=null;
    var deadline=0;
    var closed=false;
    var review=false;
    var yes=false;

    function begin(d,now) {
        if (tag==null && Match.live(d,now)) {
            var packet=d as Lang.Dictionary;
            action=packet["action"]; code=packet["code"]; tag=packet["id"];
            deadline=packet["expires"];
            return true;
        }
        if (tag!=null || !(d instanceof Lang.Dictionary) || d.size()!=4 ||
            !(d["v"] instanceof Lang.Number) || d["v"]!=13 ||
            !(d["kind"] instanceof Lang.String) || !d["kind"].equals("trial") ||
            !(d["expires"] instanceof Lang.Number) || d["expires"]<=now || d["expires"]>now+60 ||
            !(d["id"] instanceof Lang.String) || d["id"].length()!=32) { return false; }
        var id=d["id"];
        for (var i=0;i<32;i++) {
            if ("0123456789ABCDEF".find(id.substring(i,i+1))==null) { return false; }
        }
        tag=id;
        deadline=d["expires"];
        return true;
    }
    function active(now) {
        if (tag!=null && now>=deadline) { closed=true; }
        return tag!=null && !closed;
    }
    function choose(value,now) {
        if (!active(now) || review) {return;}
        yes=value;
        review=true;
    }
    function finish(now) {
        if (!active(now) || !review) {return null;}
        closed=true;
        if (action!=null) {
            return {"v"=>14,"kind"=>"answer","id"=>tag,"expires"=>deadline,"choice"=>(yes?"yes":"no")};
        }
        return {"v"=>13,"kind"=>"trialReply","id"=>tag,"expires"=>deadline,"choice"=>(yes?"yes":"no")};
    }
}

(:test)
function checkTrial(logger) {
    var p={"v"=>13,"kind"=>"trial","id"=>"ABCDEF0123456789ABCDEF0123456789","expires"=>1060};
    var t=new Trial();
    Test.assert(!t.begin(p,999));
    Test.assert(!t.begin(p,1060));
    p["kind"]="detail"; Test.assert(!t.begin(p,1000)); p["kind"]="trial";
    p["extra"]=true; Test.assert(!t.begin(p,1000)); p.remove("extra");
    Test.assert(t.begin(p,1000));
    Test.assert(!t.begin(p,1001));
    Test.assert(t.finish(1001)==null);
    t.choose(true,1002);
    t.review=false;
    Test.assert(t.finish(1003)==null);
    t.choose(false,1004);
    var r=t.finish(1005) as Lang.Dictionary;
    Test.assert(r["choice"].equals("no") && r["id"].equals(p["id"]));
    Test.assert(t.finish(1006)==null);
    t=new Trial(); t.begin(p,1000); t.choose(true,1001);
    Test.assert(t.finish(1060)==null && t.finish(1002)==null);
    t=new Trial(); t.begin(p,1000); t.choose(true,1001);
    r=t.finish(1002) as Lang.Dictionary; Test.assert(r["choice"].equals("yes"));
    return true;
}

(:test)
function checkPermission(logger) {
    var p={"v"=>14,"kind"=>"permission","action"=>"6","code"=>"0123456789AB","id"=>"123456789ABCDEF0123456789ABCDEF0","expires"=>1025};
    var t=new Trial();
    Test.assert(!t.begin(p,1025));
    Test.assert(!t.begin(p,999));
    p["action"]="3"; Test.assert(!t.begin(p,1000));p["action"]="6";
    Test.assert(t.begin(p,1000));
    Test.assert(t.finish(1001)==null);
    t.choose(true,1002);
    var r=t.finish(1003) as Lang.Dictionary;
    Test.assert(r["kind"].equals("answer") && r["id"].equals(p["id"]) && r["choice"].equals("yes"));
    Test.assert(t.finish(1004)==null);
    return true;
}
