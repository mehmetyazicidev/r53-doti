"""Real simulator notification UI with isolated application ID and no transport."""
from pathlib import Path
import subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
base=Path.home()/'Library/Application Support'
sdk=Path((base/'Garmin/ConnectIQ/current-sdk.cfg').read_text().strip())/'bin'
key=base/'R53Watch/Signing/developer-key.der'
out=root/'Build/QA40/Watch106'
out.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory() as t:
 w=Path(t)/'Watch'
 shutil.copytree(root/'Watch',w)
 m=w/'manifest.xml'
 m.write_text(m.read_text().replace('ba59e0378933468a89c34f834ecb5c58','5537482868dd454e93aa73b16510f41d'))
 p=w/'source/TrialView.mc'
 s=p.read_text().replace('System.getDeviceSettings().phoneConnected','true')
 a=s.index('        try {Communications.transmit(reply')
 b=s.index('    function linkDone',a)
 s=s[:a]+'''        System.println("SELECTED "+reply["choice"]+" "+d["summary"]);
        sent(trial,true);
    }
    var sequence=0;
    function onShow(){
        Notifications.registerForNotificationMessages(method(:onNotification));
        showNext();
    }
    function showNext(){
        sequence++;
        if(sequence>9){System.exit();return;}
        var id="ABCDEF0123456789ABCDEF"+now().toString();
        if (Projects.post({"v"=>20,"kind"=>"project","id"=>id,"expires"=>now()+25,"project"=>"Örnek Proje · 89ABCDEF","summary"=>"/bin/ls","code"=>"ABCDEF012345"})) {
            alertForProject();
        }
        System.println("POST "+sequence);
    }
''' + s[b:]
 s=s.replace('    function pulse() as Void {','''    var ticks=0;
    function pulse() as Void {
        if (!fromCard && ticks%100==0){showNext();}
        ticks++;
''')
 p.write_text(s)
 subprocess.run([sdk/'monkeyc','-f','monkey.jungle','-d','fenix847mm','-w','-y',key,'-o',out/'CARD.PRG'],cwd=w,check=True)
