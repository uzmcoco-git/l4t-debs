import runpy,types
from PyQt6.QtWidgets import QApplication
from PyQt6.QtCore import QEvent
m=runpy.run_path('port/switch-bsp-indicator'); app=QApplication([])
class Mock:
 def __init__(self,rows,cur):self.rows=rows;self.cur=cur;self.writes=[]
 def power_modes(self):return [types.SimpleNamespace(id=k,name=v) for k,v,*_ in self.rows]
 fan_modes=power_modes
 chg_modes=power_modes
 def cur_mode(self):return self.cur
 def set_mode(self,key,args):self.cur=key;self.writes.append((key,args));return True
p=Mock(m['POWER_CHOICES'],'0');f=Mock(m['FAN_CHOICES'],'0');c=Mock([('0','No Limit')],'0');calls=[];warnings=[]
def run(cmd):return {'4':1,'8':0,'3':0}.get(cmd[1],0)
for lang in ['tr','en']:
 ctl=m['TrayController'](app,p,f,c,lang,run=run,launch=lambda args:calls.append(args),config_check=lambda x:True,warning=lambda *x:warnings.append(x))
 assert ctl.power['0'].isChecked() or p.cur!='0'
 assert ctl.fan['0'].isChecked() or f.cur!='0'
 assert not ctl.chgmenu.menuAction().isVisible() and not ctl.colmenu.menuAction().isVisible()
 ctl.select_power('5');assert ctl.power['5'].isChecked()
 ctl.select_fan('2');assert ctl.fan['2'].isChecked()
 assert not ctl.stray.icon().isNull() and not ctl.ptray.icon().isNull()
 ctl._theme_filter.eventFilter(app,QEvent(QEvent.Type.ApplicationPaletteChange))
 ctl.stats_action();ctl.reboot_action();ctl.timer.stop();ctl.pmenu.deleteLater();ctl.smenu.deleteLater()
assert warnings==[]
print('PASS: Qt6 tray, TR/EN, profile mock, unsupported controls hidden, icons and theme refresh')
