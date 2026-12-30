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

# The exact startup constructor is tested against a fake AppIndicator3:
# only the nvpmodel identifier gets the themed icon, all arguments and
# the separate settings icon/title are retained.
import ast
wrapper_path = pathlib.Path(__file__).with_name("switch-bsp-indicator")
root = ast.parse(wrapper_path.read_bytes())
new_node = next(n for n in ast.walk(root)
                if isinstance(n, ast.FunctionDef) and n.name == "titled_new")
class MockAppIndicator:
    def set_title(self, title):
        self.title = title
calls = []
def original_new(identifier, icon_name, *args, **kwargs):
    calls.append((identifier, icon_name, args, kwargs))
    return MockAppIndicator()
scope = dict(original_new=original_new, display_titles=m["titles"])
exec(compile(ast.Module(body=[new_node], type_ignores=[]), str(wrapper_path), "exec"), scope)
make = scope["titled_new"]
power = make("nvpmodel", "/vendor/profiles.svg", "SYSTEM_SERVICES")
settings = make("nvpmodel_apps", "/vendor/switch.svg", "SYSTEM_SERVICES")
unrelated = make("other", "other-icon", "SYSTEM_SERVICES", example=True)
assert calls == [
    ("nvpmodel", "speedometer", ("SYSTEM_SERVICES",), {}),
    ("nvpmodel_apps", "/vendor/switch.svg", ("SYSTEM_SERVICES",), {}),
    ("other", "other-icon", ("SYSTEM_SERVICES",), {"example": True}),
]
assert power.title == m["titles"]["nvpmodel"]
assert settings.title == m["titles"]["nvpmodel_apps"]
assert not hasattr(unrelated, "title")
for theme_name in ("breeze", "breeze-dark"):
    theme = Gtk.IconTheme.new()
    theme.set_custom_theme(theme_name)
    assert theme.has_icon("speedometer"), theme_name
    pixbuf = theme.load_icon("speedometer", 22, Gtk.IconLookupFlags.FORCE_SIZE)
    assert pixbuf.get_width() == 22 and pixbuf.get_height() == 22
print("GTK Breeze light/dark 22px themed icon lookup and exact indicator-only constructor routing: PASS")
