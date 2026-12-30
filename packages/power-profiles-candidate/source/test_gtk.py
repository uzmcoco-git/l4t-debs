#!/usr/bin/env python3
"""Real GTK3 menus under Xvfb, with mock hardware and no actual actions."""
import pathlib, runpy
import gi
gi.require_version("Gtk", "3.0")
from gi.repository import Gtk
from test_profiles import Backend, Helper, Indicator
assert Gtk.init_check()[0]
m=runpy.run_path(str(pathlib.Path(__file__).with_name("switch-bsp-indicator")))
pm=Backend({"0":"Console","1":"Handheld","5":"Perf_All","6":"Perf_OC_All"},"6")
fm=Backend({"0":"Console","1":"Handheld","2":"Cool"},"1")
helper=Helper(1)
indicator=Indicator()
env=dict(gtk=Gtk,pm=pm,fm=fm,indicator=indicator,INDICATOR_ID="power",
         subprocess=helper,nvpmodel_helper_path="/mock",GET_AUTO_PROFILES="4",SET_AUTO_PROFILES="5")
c=m["ProfileMenu"](env,"tr",config_check=lambda backend: True)
menu=c.build()
assert len(menu.get_children())==11
assert not any(x.get_active() for x in c.power.values())
assert c.fan["1"].get_active() and c.auto_item.get_active()
assert pm.calls==fm.calls==helper.writes==[]
c.power["5"].activate()
assert pm.calls==[("5",("pkexec",),False)] and fm.calls==[]
assert c.power["5"].get_active() and c.fan["1"].get_active()
c.fan["2"].activate()
assert fm.calls==[("2",("pkexec",),False)] and len(pm.calls)==1
assert c.fan["2"].get_active() and c.power["5"].get_active()
pm.current="0"; fm.current="0"; c.refresh()
assert c.power["0"].get_active() and c.fan["0"].get_active()
assert len(pm.calls)==1 and len(fm.calls)==1 and helper.writes==[]
print("Actual GTK3 menu construction, six independent choices and no accidental hardware dispatch: PASS")
