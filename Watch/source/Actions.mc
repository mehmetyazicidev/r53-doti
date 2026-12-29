using Toybox.Background;
using Toybox.Communications;
using Toybox.Lang;
using Toybox.Notifications;
using Toybox.System;
using Toybox.Test;
using Toybox.Time;

(:background)
module Actions {
    function post(d as Lang.Dictionary) {
        if (!Match.live(d,Time.now().value())) {return;}
        var command=Match.command(d["action"]);
        var code=d["code"].substring(0,6);
        Notifications.showNotification(command,"R53Watch · "+code,{
            :body=>"Sandbox dışı · Tek seferlik\n"+command+" · "+code,
            :data=>d,
            :actions=>[
                {:label=>"Reddet",:data=>2},
                {:label=>"Onayla",:data=>1}
            ],
            :dismissPrevious=>true
        });
    }

    // Only a selected action on a still-valid v14 permission can produce a reply.
    function answer(kind,action,d,now) {
        if (kind!=Notifications.NOTIFICATION_MESSAGE_TYPE_SELECTED ||
            !(action instanceof Lang.Number) || (action!=1 && action!=2) ||
            !Match.live(d,now)) {return null;}
        var p=d as Lang.Dictionary;
        return {"v"=>14,"kind"=>"answer","id"=>p["id"],"expires"=>p["expires"],
                "choice"=>(action==1?"yes":"no")};
    }
}

(:test)
function checkActions(logger) {
    var d={"v"=>14,"kind"=>"permission","action"=>"6","code"=>"ABCDEF012345",
        "id"=>"123456789ABCDEF0123456789ABCDEF0","expires"=>1025};
    var select=Notifications.NOTIFICATION_MESSAGE_TYPE_SELECTED;
    var dismiss=Notifications.NOTIFICATION_MESSAGE_TYPE_DISMISSED;
    Test.assert(Actions.answer(dismiss,1,d,1000)==null);
    Test.assert(Actions.answer(select,null,d,1000)==null);
    Test.assert(Actions.answer(select,3,d,1000)==null);
    Test.assert(Actions.answer(select,1,d,1025)==null);
    Test.assert(Actions.answer(select,1,d,999)==null);
    var yes=Actions.answer(select,1,d,1000) as Lang.Dictionary;
    var no=Actions.answer(select,2,d,1000) as Lang.Dictionary;
    Test.assert(yes["choice"].equals("yes") && no["choice"].equals("no"));
    Test.assert(yes["id"].equals(d["id"]) && yes["expires"]==1025 && no["id"].equals(d["id"]));
    var expected={"2"=>"/bin/pwd","6"=>"/usr/bin/true","7"=>"/usr/bin/uname",
        "8"=>"/usr/bin/sw_vers","9"=>"/usr/bin/uname -m","A"=>"/usr/bin/xcode-select -p"};
    var keys=expected.keys();
    for (var i=0;i<keys.size();i++) {
        var key=keys[i];
        d["action"]=key;
        Test.assert(Match.live(d,1000) && Match.command(key).equals(expected[key]));
        Test.assert(Actions.answer(select,1,d,1000)!=null && Actions.answer(select,2,d,1000)!=null);
    }
    d["action"]="B"; Test.assert(Actions.answer(select,1,d,1000)==null);
    d["action"]="3"; Test.assert(Actions.answer(select,1,d,1000)==null);
    d["action"]="2"; d["kind"]="detail"; Test.assert(Actions.answer(select,1,d,1000)==null);
    return true;
}

(:background)
class CardSender extends Communications.ConnectionListener {
    function initialize(){ConnectionListener.initialize();}
    function onComplete() as Void {Background.exit(null);}
    function onError() as Void {Background.exit(null);}
}
