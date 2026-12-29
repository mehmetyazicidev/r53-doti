    var stage=0;
    function pulse() as Void {
        stage++;
        var input=new TrialInput(self);
        var top=new SimEvent([227,206]);
        var bottom=new SimEvent([227,289]);
        var enter=new SimEvent(WatchUi.KEY_ENTER);
        var back=new SimEvent(WatchUi.KEY_ESC);
        switch(stage) {
            case 1: input.onKey(enter);break;
            case 2: input.onKey(new SimEvent(WatchUi.KEY_UP));break;
            case 3: input.onKey(enter);break;
            case 4: input.onKey(back);break;
            case 5: input.onTap(top);break;
            case 6: input.onTap(top);break;
            case 7: input.onTap(top);break;
            case 8: input.onTap(bottom);break;
            case 9: input.onTap(top);break;
            case 10: input.onKey(new SimEvent(WatchUi.KEY_DOWN));break;
            case 11: input.onTap(bottom);break;
            case 12: input.onTap(top);break;
            case 13: input.onTap(top);break;
            case 14: input.onTap(top);break;
            case 15: input.onTap(bottom);break;
            case 16: input.onTap(top);break;
            case 40: input.onKey(back);break;
        }
        stepPulse();
        if (stage<=16 || stage==39) {
            System.println("SCREEN "+stage+" request="+step+" review="+trial.review+" yes="+trial.yes+" cursor="+cursor+" "+status);
        }
    }
