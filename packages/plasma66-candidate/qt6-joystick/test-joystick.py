import runpy
from PyQt6.QtWidgets import QApplication
m=runpy.run_path("switch-joystick-qt6.py")
info=[(i,-32767,32767,250,1500) for i in (0,1,3,4)]
previous=[{"coef":[-1500,1500,18035,18035],"prec":250,"type":1} for i in info]
centers=[[0]*40 for i in info]
vals=m["coefficients"](info,centers,[-32767]*4,[32767]*4,previous)
assert vals[0]["coef"]==[-1500,1500,(1<<29)//31267,(1<<29)//31267]
try:m["coefficients"](info,centers,[-4000]*4,[4000]*4,previous)
except ValueError:pass
else:raise AssertionError("incomplete sweep accepted")
try:m["coefficients"](info,[[28000]*40]*4,[-32767]*4,[32767]*4,previous)
except ValueError:pass
else:raise AssertionError("off-center sample accepted")
assert previous[0]["coef"]==[-1500,1500,18035,18035]
app=QApplication([])
w=m["Wizard"]("Nintendo Switch Lite Gamepad",info,lambda:[0]*4,previous)
w.show();app.processEvents();w.reject()
assert w.result_values is None
print("PASS: coefficients, incomplete swipe, invalid center, cancel without device write")
