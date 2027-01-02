/* SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only */
#include "x11keysender.h"
#include <X11/Xlib.h>
#include <X11/keysym.h>
#include <X11/Xutil.h>
#include <cassert>
#include <chrono>
#include <thread>
#include <iostream>
static bool saw(Display *d,KeySym symbol){
 auto until=std::chrono::steady_clock::now()+std::chrono::seconds(2);
 while(std::chrono::steady_clock::now()<until){
  while(XPending(d)){XEvent ev;XNextEvent(d,&ev);
   if(ev.type==KeyPress){KeySym sym=0;char text[16];XLookupString(&ev.xkey,text,sizeof(text),&sym,nullptr);if(sym==symbol)return true;}
  }
  std::this_thread::sleep_for(std::chrono::milliseconds(10));
 }
 return false;
}
int main(int argc,char **argv){
 auto*d=XOpenDisplay(nullptr);assert(d);auto root=DefaultRootWindow(d);
 Window target=XCreateSimpleWindow(d,root,0,0,200,100,0,0,0);
 XSelectInput(d,target,KeyPressMask|KeyReleaseMask);XMapWindow(d,target);XSync(d,False);XSetInputFocus(d,target,RevertToParent,CurrentTime);XSync(d,False);
 X11KeySender sender;assert(sender.available());
 assert(sender.send(XK_a,0));assert(saw(d,XK_a));
 assert(sender.send(XK_A,0));assert(saw(d,XK_A));
 assert(sender.send(XK_BackSpace,0));assert(saw(d,XK_BackSpace));
 if(argc>1){assert(sender.send(XK_scedilla,0));assert(saw(d,XK_scedilla));}
 assert(!sender.send(XK_a,target)); // Never target the keyboard window.
 XDestroyWindow(d,target);XCloseDisplay(d);std::cout<<"PASS explicit XTEST keyboard events, protected focus, current layout\n";
}
