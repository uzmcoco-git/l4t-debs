/* SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only */
#pragma once
#include <QQuickItem>
#include <QQuickWindow>
#include <QVirtualKeyboardInputEngine>
#include <qqmlintegration.h>
#include "x11keysender.h"
class InputListenerItem : public QQuickItem {
 Q_OBJECT
 QML_ELEMENT
 Q_PROPERTY(QVirtualKeyboardInputEngine *engine WRITE setEngine)
 Q_PROPERTY(bool keyboardNavigationActive MEMBER m_keyboardNavigationActive)
public:
 InputListenerItem();
 void setEngine(QVirtualKeyboardInputEngine *);
 QVariant inputMethodQuery(Qt::InputMethodQuery) const override;
 void keyPressEvent(QKeyEvent *) override;
 void keyReleaseEvent(QKeyEvent *) override;
 void inputMethodEvent(QInputMethodEvent *) override;
Q_SIGNALS:
 void keyNavigationPressed(int key);
 void keyNavigationReleased(int key);
private:
 void sendText(const QString &text);
 X11KeySender m_sender;
 bool m_keyboardNavigationActive=false;
};
