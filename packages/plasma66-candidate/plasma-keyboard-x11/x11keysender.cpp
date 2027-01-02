/* SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only */
#include "x11keysender.h"
#include <X11/Xlib.h>
#include <X11/XKBlib.h>
#include <X11/keysym.h>
#include <X11/extensions/XTest.h>
#include <array>
#include <vector>
struct X11KeySender::Private {
 Display *display=nullptr;
 bool xtest=false;
};
X11KeySender::X11KeySender():d(std::make_unique<Private>()) {
 d->display=XOpenDisplay(nullptr);
 int a,b,c,e;
 if(d->display)d->xtest=XTestQueryExtension(d->display,&a,&b,&c,&e);
}
X11KeySender::~X11KeySender(){if(d->display)XCloseDisplay(d->display);}
bool X11KeySender::available() const{return d->display&&d->xtest;}
bool X11KeySender::send(uint32_t sym,unsigned long panel,unsigned int extra){
 if(!available()||!sym)return false;
 auto *display=d->display;
 Window focused=0;int revert=0;XGetInputFocus(display,&focused,&revert);
 if(focused==None||focused==PointerRoot||focused==DefaultRootWindow(display)||focused==panel)return false;
 // Refuse to deliver to a descendant of the panel itself.
 for(Window w=focused;w&&w!=DefaultRootWindow(display);){
  if(w==panel)return false;
  Window root=0,parent=0,*children=nullptr;unsigned int n=0;
  if(!XQueryTree(display,w,&root,&parent,&children,&n))return false;
  if(children)XFree(children);
  if(parent==w)return false;w=parent;
 }
 XkbStateRec state{};
 if(XkbGetState(display,XkbUseCoreKbd,&state)!=Success)return false;
 if(state.base_mods&(ShiftMask|ControlMask|Mod1Mask|Mod4Mask|Mod5Mask))return false;
 int minCode,maxCode;XDisplayKeycodes(display,&minCode,&maxCode);
 unsigned int mask=0;KeyCode code=0;
 // Use the server's active key map and group. Never rewrite global mappings.
 for(unsigned int candidate:std::array<unsigned int,4>{0,ShiftMask,Mod5Mask,ShiftMask|Mod5Mask}){
  for(int k=minCode;k<=maxCode;k++){
   KeySym actual=NoSymbol;unsigned int consumed=0;
   if(XkbLookupKeySym(display,k,XkbBuildCoreState(candidate|state.locked_mods|state.latched_mods,state.group),&consumed,&actual)&&actual==sym){
    code=KeyCode(k);mask=candidate|extra;break;
   }
  }
  if(code)break;
 }
 if(!code)return false;
 std::vector<KeyCode> modifiers;
 auto add=[&](unsigned int bit,KeySym symbol){
  if(!(mask&bit))return true;KeyCode k=XKeysymToKeycode(display,symbol);if(!k)return false;modifiers.push_back(k);return true;
 };
 if(!add(ShiftMask,XK_Shift_L)||!add(ControlMask,XK_Control_L)||!add(Mod1Mask,XK_Alt_L)||!add(Mod4Mask,XK_Super_L)||!add(Mod5Mask,XK_ISO_Level3_Shift))return false;
 Window current;XGetInputFocus(display,&current,&revert);if(current!=focused)return false;
 for(auto k:modifiers)XTestFakeKeyEvent(display,k,True,CurrentTime);
 XTestFakeKeyEvent(display,code,True,CurrentTime);
 XTestFakeKeyEvent(display,code,False,CurrentTime);
 for(auto it=modifiers.rbegin();it!=modifiers.rend();++it)XTestFakeKeyEvent(display,*it,False,CurrentTime);
 XSync(display,False);
 return true;
}
