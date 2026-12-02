#include "Window.h"
#include "GL.h"

#include "Array.h"
#include "Keyboard.h"
#include "Matrix.h"
#include "Mouse.h"
#include "Pointer.h"
#include "Renderer.h"
#include "String.h"
#include "Texture2D.h"
#include "Viewport.h"

#include "SFML/Graphics.hpp"

namespace {
  Vector<Window>& GetStack() {
    static Vector<Window> stack;
    return stack;
  }

  void ProcessMouseEvent(sf::Mouse::Button button, bool pressed) {
    switch (button) {
      case sf::Mouse::Left:
        Mouse_SetPressed(MouseButton_Left, pressed); break;
      case sf::Mouse::Right:
        Mouse_SetPressed(MouseButton_Right, pressed); break;
      case sf::Mouse::Middle:
        Mouse_SetPressed(MouseButton_Middle, pressed); break;
      case sf::Mouse::XButton1:
        Mouse_SetPressed(MouseButton_X1, pressed); break;
      case sf::Mouse::XButton2:
        Mouse_SetPressed(MouseButton_X2, pressed); break;
      default: break;
    }
  }

  struct WindowImpl : public WindowT {
    sf::RenderWindow impl;
    String title;
    Viewport viewport;
    V2U size;
    uint bpp;
    bool captureMouse;
    bool hasFocus;
    bool present;
    bool closeRequested;

    WindowImpl(
        String const& title,
        V2U const& size,
        bool border,
        bool fullscreen) :
      title(title),
      size(size),
      bpp(32),
      captureMouse(false),
      hasFocus(true),
      present(true),
      closeRequested(false)
    {
      viewport = Viewport_Create(0, size, 1, true);
      impl.create(
        sf::VideoMode(size.x, size.y, bpp),
        title,
        fullscreen
          ? sf::Style::Fullscreen 
          : border
            ? sf::Style::Default
            : sf::Style::None);
      impl.setMouseCursorVisible(false);
      impl.setView(sf::View(sf::FloatRect(0, 0, size.x, size.y)));
      viewport->size = size;

      // sf::Vector2i p = sf::Mouse::getPosition(impl);
      // sf::Mouse::setPosition(p, impl);
    }

    void Close() {
      impl.close();
    }

    bool CloseRequested() const {
      return closeRequested;
    }

    void Display() {
      if (present)
        impl.display();
      else
        glFinish();
    }

    void* GetImplData() {
      return &impl;
    }

    V2U GetSize() const {
      return size;
    }

    bool HasFocus() const {
      return hasFocus;
    }

    bool IsOpen() const {
      return impl.isOpen();
    }

    void SetCaptureMouse(bool captureMouse) {
      this->captureMouse = captureMouse;
    }

    void SetCursorVisible(bool visible) {
      impl.setMouseCursorVisible(visible);
    }

    void SetFullscreen() {
      impl.create(sf::VideoMode(size.x, size.y, bpp), title, sf::Style::Fullscreen);
      viewport->size.x = (float)impl.getSize().x;
      viewport->size.y = (float)impl.getSize().y;
      impl.setMouseCursorVisible(false);
    }

    void SetIcon(Texture2D const& icon) {
      Array<uchar> buf(icon->GetMemory());
      icon->GetData(buf.data());
      impl.setIcon(
        icon->GetWidth(),
        icon->GetHeight(),
        (sf::Uint8 const*)buf.data());
    }

    void SetPosition(V2I const& p) {
      impl.setPosition(sf::Vector2i(p.x, p.y));
    }

    void SetPresent(bool present) {
      this->present = present;
    }

    void SetSync(bool sync) {
      impl.setVerticalSyncEnabled(sync);
    }

    void Update() {
      sf::Event e;
      while (impl.pollEvent(e)) {
        /* The test harness drives input itself; drop real input events so
           someone using the desktop can't disturb a run. */
        if (Mouse_IsSynthetic() && (
              e.type == sf::Event::MouseButtonPressed ||
              e.type == sf::Event::MouseButtonReleased ||
              e.type == sf::Event::MouseMoved ||
              e.type == sf::Event::MouseWheelMoved))
          continue;
        if (Keyboard_IsSynthetic() && (
              e.type == sf::Event::KeyPressed ||
              e.type == sf::Event::TextEntered))
          continue;

        if (e.type == sf::Event::Resized) {
          float w = (float)e.size.width;
          float h = (float)e.size.height;
          impl.setView(sf::View(sf::FloatRect(0, 0, w, h)));
          size.x = e.size.width;
          size.y = e.size.height;
          viewport->size = V2(w, h);
          /* (in the log: a fault on one machine at one size of window is
             found by the size it was, 2026-11-17) */
          printf("window resized: %u by %u\n", (unsigned)e.size.width, (unsigned)e.size.height);
          fflush(stdout);
        }

        else if (e.type == sf::Event::KeyPressed) {
          if (e.key.code != sf::Keyboard::Unknown)
            Keyboard_AddDown((int)e.key.code);
        }

        else if (e.type == sf::Event::MouseButtonPressed)
          ProcessMouseEvent(e.mouseButton.button, true);

        else if (e.type == sf::Event::MouseButtonReleased)
          ProcessMouseEvent(e.mouseButton.button, false);

        else if (e.type == sf::Event::MouseMoved) {
          V2I p(e.mouseMove.x, e.mouseMove.y);

          if (captureMouse) {
            const V2I borderSize = 1;
            V2I s = (V2I)size - borderSize;
            if (p.x < borderSize.x ||
                p.y < borderSize.y ||
                p.x > s.x ||
                p.y > s.y)
            {
              p = Clamp(p, borderSize, s);
              Mouse_SetPos(p);
            }
          }
          Mouse_UpdatePos(p);  
        }

        else if (e.type == sf::Event::MouseWheelMoved && hasFocus) {
          /* TODO : Improve precision on Windows. */
          Mouse_SetScrollDelta((float)e.mouseWheel.delta);
        }

        else if (e.type == sf::Event::Closed)
          closeRequested = true;

        else if (e.type == sf::Event::GainedFocus)
          hasFocus = true;

        else if (e.type == sf::Event::LostFocus)
          hasFocus = false;

        else if (e.type == sf::Event::TextEntered) {
          if (e.text.unicode >= 32 && e.text.unicode <= 126)
            Keyboard_AddText((char)e.text.unicode);
        }
      }
    }
  };
}

Window Window_Create(
  String const& title,
  V2U const& size,
  bool border,
  bool fullscreen)
{
  return new WindowImpl(title, size, border, fullscreen);
}

Window Window_Get() {
  return GetStack().size() ? GetStack().back() : nullptr;
}

void Window_Pop() {
  Viewport_Pop();
  GetStack().pop();
}

void Window_Push(Window const& window) {
  GetStack().push(window);
  Viewport_Push(((WindowImpl*)window.t)->viewport);
}
