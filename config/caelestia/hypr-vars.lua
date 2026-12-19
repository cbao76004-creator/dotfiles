-- Phím tắt GNOME (Nobara) chuyển sang Caelestia. Ghi đè biến trong ~/.config/hypr/variables.lua
-- Gán "" để tắt một phím tắt của Caelestia.
return {
    -- App
    terminal                   = "ghostty",
    fileExplorer               = "nautilus",
    volumeStep                 = 6,

    -- Con trỏ chuột: Fluent (thân tối, viền trắng). Cài ở ~/.local/share/icons. Cũ: sweet-cursors
    cursorTheme                = "Fluent-cursors",
    cursorSize                 = 24,

    -- Khe hở quanh cửa sổ (trên phải dưới trái): phía trên chỉ 6px để cửa sổ nằm sát dynamic island
    windowGapsOut              = { top = 6, right = 10, bottom = 10, left = 10 },
    singleWindowGapsOut        = { top = 6, right = 20, bottom = 20, left = 20 },

    -- Kính mờ: làm mờ mạnh hơn (mặc định Caelestia: size 8, passes 2)
    blurSize                   = 10,
    blurPasses                 = 3,

    -- App mở bằng phím (GNOME: Super+Q ghostty, Super+E Files, Super+W trình duyệt)
    kbTerminal                 = "SUPER + Q",
    kbFileExplorer             = "SUPER + E",
    kbBrowser                  = "SUPER + W",

    -- Cửa sổ
    kbCloseWindow              = "ALT + F4",
    kbWindowBorderedFullscreen = { "SUPER + D", "SUPER + ALT + F", "ALT + F10" },            -- Alt+F10 = phóng to
    kbWindowCycleNext          = { "ALT + TAB", "SUPER + TAB" },
    kbWindowCyclePrev          = { "SHIFT + ALT + TAB", "SHIFT + SUPER + TAB" },

    -- "Thu nhỏ" (Super+H): Hyprland không có minimize, nên đẩy cửa sổ vào workspace ẩn.
    -- Super+Shift+H mở/đóng workspace ẩn đó để lấy cửa sổ lại.
    kbMoveWinToWsSpecial       = { "SUPER + H", "SUPER + ALT + S", "CTRL + SUPER + SHIFT + Up" },
    kbSpecialWs                = "SUPER + SHIFT + H",

    -- Workspace (GNOME: Super+PgUp/PgDn, Ctrl+Alt+mũi tên, Super+Alt+trái/phải)
    kbNextWs                   = { "SUPER + mouse_down", "SUPER + Page_Down", "CTRL + SUPER + Right",
                                   "CTRL + ALT + Right", "CTRL + ALT + Down", "SUPER + ALT + Right" },
    kbPrevWs                   = { "SUPER + mouse_up", "SUPER + Page_Up", "CTRL + SUPER + Left",
                                   "CTRL + ALT + Left", "CTRL + ALT + Up", "SUPER + ALT + Left" },
    kbMoveWinToWsNext          = { "SUPER + ALT + mouse_down", "SUPER + ALT + Page_Down", "CTRL + SUPER + SHIFT + Right",
                                   "SUPER + SHIFT + Page_Down", "CTRL + SHIFT + ALT + Right", "CTRL + SHIFT + ALT + Down",
                                   "SUPER + SHIFT + ALT + Right" },
    kbMoveWinToWsPrev          = { "SUPER + ALT + mouse_up", "SUPER + ALT + Page_Up", "CTRL + SUPER + SHIFT + Left",
                                   "SUPER + SHIFT + Page_Up", "CTRL + SHIFT + ALT + Left", "CTRL + SHIFT + ALT + Up",
                                   "SUPER + SHIFT + ALT + Left" },
    -- Super+Alt+trái/phải giờ là chuyển workspace (như GNOME), nên bỏ khỏi phím đổi kích thước
    kbWindowDecreaseWidth      = "SUPER + Minus",
    kbWindowIncreaseWidth      = "SUPER + Equal",

    -- Shell
    kbLauncher                 = { "SUPER + SUPER_L", "SUPER + A", "SUPER + K", "ALT + F2" },   -- Super+A app, Super+K tìm, Alt+F2 chạy lệnh
    kbShowPanels               = "SUPER + S",                                           -- Super+S cài đặt nhanh
    kbShowSidebar              = "SUPER + N",                                           -- Super+N thông báo
    -- Ctrl+Shift+Del (tắt máy) và Ctrl+Shift+Backspace (khởi động lại) mở menu nguồn có xác nhận, như GNOME
    kbSession                  = { "CTRL + ALT + Delete", "CTRL + SHIFT + Delete", "CTRL + SHIFT + Backspace" },

    -- Chụp / quay màn hình
    kbScreenshot               = "SHIFT + Print",
    kbScreenshotFreeze         = "SUPER + SHIFT + S",
    kbRecord                   = "CTRL + SHIFT + ALT + R",

    -- Nhường phím cho app riêng của mày (xem hypr-user.lua)
    kbSleep                    = "",   -- Super+Shift+L = Steam
    kbSystemMonitorWs          = "",   -- Ctrl+Shift+Esc = Mission Center
    kbCommunicationWs          = "",   -- Tắt Super+D (mở workspace Discord)
}
