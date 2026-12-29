from pathlib import Path
import os,shutil,subprocess,tempfile
root=Path(__file__).resolve().parents[1]
base=Path.home()/'Library/Application Support'
sdk=Path((base/'Garmin/ConnectIQ/current-sdk.cfg').read_text().strip())/'bin'
key=base/'R53Watch/Signing/developer-key.der'
out=root/'Build'/'QA40'/'Watch106'
out.mkdir(parents=True,exist_ok=True)
def compile(name,*args):
    subprocess.run([sdk/'monkeyc','-f','monkey.jungle','-w','-y',key,'-o',out/name,*args],check=True)
with tempfile.TemporaryDirectory() as tmp:
    os.chdir(shutil.copytree(root/'Watch',Path(tmp)/'Watch'))
    compile('R53Doti.iq','-e','-r')
    compile('R53DOTI.PRG','-d','fenix847mm','-r')
    compile('UNIT.PRG','-d','fenix847mm','-t')
    p=Path('manifest.xml')
    p.write_text(p.read_text().replace('ba59e0378933468a89c34f834ecb5c58','5537482868dd454e93aa73b16510f41d'))
    p=Path('source/TrialView.mc')
    s=p.read_text().replace('System.getDeviceSettings().phoneConnected','true')
    # Isolated simulator only. No phone transmission or real command.
    preview=s[:s.index('    function onShow(){')]+"""
    function onShow(){
        Projects.post({"v"=>20,"kind"=>"project","id"=>"ABCDEF0123456789ABCDEF0123456789","expires"=>now()+25,
            "project"=>"Bisikletli Gezgin · 89ABCDEF","summary"=>"/bin/ls","code"=>"ABCDEF012345"});
    }
"""+s[s.index('    function linkDone'):]
    p.write_text(preview)
    compile('PREVIEW.PRG','-d','fenix847mm')
    a=s.index('    function onShow(){');b=s.index('    function linkDone',a)
    s=s[:a]+'''    var step=0;
    function onShow(){ticker.start(method(:pulse),250,true);}
    function advance(){
        step+=1;
        var id="123456789ABCDEF0123456789ABCDE0"+step.toString();
        acceptPacket({"v"=>14,"kind"=>"permission","action"=>(step==1?"A":"8"),"expires"=>now()+(step==4?4:25),"code"=>"A05BDE123456","id"=>id});
    }
'''+s[b:]
    s=s.replace('if (!trial.active(now())) {System.exit();}','if (!trial.active(now())) {advance();return;}')
    s=s.replace('try { Communications.transmit(reply,null,new TrialListener(self,trial)); }','try { sent(trial,step!=3); }')
    s=s.replace('dc.clear();','dc.clear();label(dc,15,"SIM",Graphics.COLOR_LT_GRAY);')
    p.write_text(s)
    compile('SCREENS.PRG','-d','fenix847mm')
    s=s.replace("    function pulse() as Void {",(root/'QA/screen-steps.mc').read_text()+"    function stepPulse() as Void {")
    s+="""
class SimEvent {
    var value;
    function initialize(v){value=v;}
    function getKey(){return value;}
    function getCoordinates(){return value;}
}
"""
    p.write_text(s)
    # Only the scripted fixture uses synthetic events, not SDK KeyEvent instances.
    s=s.replace('onKey(', 'simKey(').replace('onTap(', 'simTap(')
    p.write_text(s)
    compile('STEPS.PRG','-d','fenix847mm')
    s="using Toybox.Test;\n"+s.replace('function now(){ return Time.now().value(); }','function now(){ return 1000+stage/4; }')
    s+="""
(:test)
function checkScreenSteps(logger) {
    var v=new TrialView();
    v.linkSeq=2;
    v.linkDone(2,true,true);
    v.linkDone(1,false,false);
    Test.assert(v.linkStatus.equals("Yanıt iletildi"));
    v.linkDone(2,true,false);
    Test.assert(v.linkStatus.equals("Yanıt hatası"));
    for (var i=1;i<=39;i++) {
        v.pulse();
        if(i==3) {Test.assert(v.trial.review && v.trial.yes);}
        if(i==4 || i==6) {Test.assert(!v.trial.review);}
        if(i==8 || i==12) {Test.assert(v.trial.closed && v.status.equals("Mac’ten kontrol et"));}
        if(i==11) {Test.assert(v.trial.review && !v.trial.yes);}
        if(i==15) {Test.assert(v.status.equals("Gönderilemedi"));}
    }
    Test.assert(v.step==4 && v.status.equals("Süre doldu"));
    return true;
}
"""
    p.write_text(s)
    compile('FLOW.PRG','-d','fenix847mm','-t')
