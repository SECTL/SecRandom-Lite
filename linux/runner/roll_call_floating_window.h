#ifndef RUNNER_ROLL_CALL_FLOATING_WINDOW_H_
#define RUNNER_ROLL_CALL_FLOATING_WINDOW_H_

#include <gtk/gtk.h>

#include <functional>

// A small always-on-top square window that acts only as a rollcall shortcut.
// Clicking it brings the main window forward and asks Dart to open the
// rollcall page; the shortcut itself stays visible.
// It is deliberately non-activating: showing, dragging or clicking it
// never pulls focus away from whatever the user was doing.
class RollCallFloatingWindow {
 public:
  using Callback = std::function<void()>;

  explicit RollCallFloatingWindow(GtkWindow* main_window);
  ~RollCallFloatingWindow();

  RollCallFloatingWindow(const RollCallFloatingWindow&) = delete;
  RollCallFloatingWindow& operator=(const RollCallFloatingWindow&) = delete;

  void SetAppearance(int size, unsigned int color);
  bool Show();
  void Hide();
  void Destroy();

  void SetOpenedCallback(Callback callback);

 private:
  static gboolean OnDraw(GtkWidget* widget, cairo_t* cr, gpointer user_data);
  static gboolean OnButtonPress(GtkWidget* widget, GdkEvent* event,
                                gpointer user_data);
  static gboolean OnMotion(GtkWidget* widget, GdkEvent* event,
                           gpointer user_data);
  static gboolean OnButtonRelease(GtkWidget* widget, GdkEvent* event,
                                  gpointer user_data);
  static gboolean OnDeleteEvent(GtkWidget* widget, GdkEvent* event,
                                gpointer user_data);
  static void OnWindowDestroyed(GtkWidget* widget, gpointer user_data);
  static void OnScreenChanged(GdkScreen* screen, gpointer user_data);

  bool Create();
  void Draw(cairo_t* cr);
  void ActivateMainWindow();
  void EnsureOnScreen();
  void DisconnectScreenHandlers();
  bool IsUsablePoint(int x, int y) const;
  bool LoadPosition(int* x, int* y) const;
  void SavePosition(int x, int y) const;

  GtkWindow* main_window_ = nullptr;
  GtkWindow* window_ = nullptr;
  GtkWidget* drawing_area_ = nullptr;
  GdkScreen* screen_ = nullptr;
  gulong monitors_changed_handler_ = 0;
  gulong size_changed_handler_ = 0;

  int size_ = 64;
  unsigned int color_ = 0xFF66CCFF;
  int position_x_ = 0;
  int position_y_ = 0;
  bool has_rgba_ = false;

  Callback opened_callback_;
  double drag_offset_x_ = 0.0;
  double drag_offset_y_ = 0.0;
  double press_x_ = 0.0;
  double press_y_ = 0.0;
  bool dragging_ = false;
  bool moved_ = false;
};

#endif  // RUNNER_ROLL_CALL_FLOATING_WINDOW_H_
