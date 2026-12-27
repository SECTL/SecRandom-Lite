#include "my_application.h"

int main(int argc, char** argv) {
  // The floating rollcall window relies on X11 window positioning and
  // keep-above hints. Under a Wayland session, use XWayland when available so
  // those hints still work; fall back to Wayland when X11 is unavailable.
  if (g_getenv("GDK_BACKEND") == nullptr &&
      g_getenv("WAYLAND_DISPLAY") != nullptr &&
      g_getenv("DISPLAY") != nullptr) {
    if (!g_setenv("GDK_BACKEND", "x11", TRUE)) {
      g_warning("Unable to select the X11 backend");
    }
  }

  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
