/* SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only */
#pragma once
#include <cstdint>
#include <memory>
class X11KeySender {
public:
    X11KeySender();
    ~X11KeySender();
    bool available() const;
    // Send a single explicitly selected key to the currently focused non-panel window.
    // No clipboard, keymap changes, keyboard grab, or reading client text.
    bool send(uint32_t keysym, unsigned long panel, unsigned int extraModifiers=0);
private:
    struct Private;
    std::unique_ptr<Private> d;
};
