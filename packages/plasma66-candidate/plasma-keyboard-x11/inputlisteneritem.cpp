/* SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only */
#include "inputlisteneritem.h"
#include <QGuiApplication>
#include <QInputMethod>
#include <QInputMethodEvent>
#include <QKeyEvent>
#include <QTimer>
#include <QDebug>
#include <QtGui/private/qxkbcommon_p.h>
#include <xkbcommon/xkbcommon.h>
namespace {
constexpr unsigned int xShift=1u, xControl=4u, xAlt=8u, xSuper=64u;
}
InputListenerItem::InputListenerItem() {
 setFlag(ItemAcceptsInputMethod,true);
 connect(this,&QQuickItem::windowChanged,this,[this](QQuickWindow *w){
  if(!w)return;
  QTimer::singleShot(100,this,[this]{
   forceActiveFocus();
   QGuiApplication::inputMethod()->update(Qt::ImQueryAll);
   QGuiApplication::inputMethod()->show();
  });
 });
 if(!m_sender.available())qWarning("X11 virtual keyboard: XTEST is not available");
}
void InputListenerItem::setEngine(QVirtualKeyboardInputEngine *){}
QVariant InputListenerItem::inputMethodQuery(Qt::InputMethodQuery q)const{
 if(q==Qt::ImEnabled)return m_sender.available();
 // X11 has no trusted surrounding-text contract for arbitrary clients:
 // disable prediction, replacement and autocapitalization everywhere.
 if(q==Qt::ImHints)return QVariant::fromValue<int>(Qt::ImhNoPredictiveText|Qt::ImhNoAutoUppercase|Qt::ImhSensitiveData);
 if(q==Qt::ImCursorPosition||q==Qt::ImAnchorPosition)return 0;
 if(q==Qt::ImSurroundingText||q==Qt::ImCurrentSelection||q==Qt::ImTextBeforeCursor||q==Qt::ImTextAfterCursor)return QString();
 return {};
}
void InputListenerItem::sendText(const QString &text){
 if(!window()||!window()->isExposed())return;
 for(uint c:text.toUcs4()){
  auto sym=xkb_utf32_to_keysym(c);
  if(!m_sender.send(sym,window()->winId())){
   // Do not log typed characters/passwords.
   qWarning("X11 virtual keyboard: character unavailable in active XKB layout or focus changed");break;
  }
 }
}
void InputListenerItem::keyPressEvent(QKeyEvent *ev){ev->accept();}
void InputListenerItem::keyReleaseEvent(QKeyEvent *ev){
 if(!window()||!window()->isExposed()||ev->key()==Qt::Key_Context1)return;
 auto mods=ev->modifiers();unsigned int m=0;
 if(mods&Qt::ControlModifier)m|=xControl;
 if(mods&Qt::AltModifier)m|=xAlt;
 if(mods&Qt::MetaModifier)m|=xSuper;
 if((mods&Qt::ShiftModifier)&&m)m|=xShift;
 if(!m&&!ev->text().isEmpty()&&ev->key()!=Qt::Key_Return&&ev->key()!=Qt::Key_Enter&&ev->key()!=Qt::Key_Backspace&&ev->key()!=Qt::Key_Tab&&ev->key()!=Qt::Key_Escape){
  sendText(ev->text());ev->accept();return;
 }
 const auto keys=QXkbCommon::toKeysym(ev);
 for(auto sym:keys){if(m_sender.send(sym,window()->winId(),m))break;}
 ev->accept();
}
void InputListenerItem::inputMethodEvent(QInputMethodEvent *ev){
 if(ev->replacementLength()==0&&ev->replacementStart()==0&&!ev->commitString().isEmpty())sendText(ev->commitString());
 ev->accept();
}
#include "moc_inputlisteneritem.cpp"
