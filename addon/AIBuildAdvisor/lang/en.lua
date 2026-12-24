-- English strings. They are also the fallback for every other language.
-- Add translations to the other lang/*.lua files with the same keys; missing keys fall back to English.
AIBuildAdvisor = AIBuildAdvisor or {}
AIBuildAdvisor.Strings = AIBuildAdvisor.Strings or {}

AIBuildAdvisor.Strings.en = {
    CONNECT_CONFIRM = "Confirm the dialog to open the sign-in page. The companion app must be running.",
    CONNECT_URL = "Open this URL in your browser to connect: %s",
    BUILD_CAPTURED = "Build captured. Reloading UI to send it to the companion...",
    RESULTS_READY = "Your AI recommendations are ready!",
    BUILD_SENT = "Your build was sent. Press |cDDBB6BCheck for results|r in the Advice tab once the companion is done.",
    LAUNCHER_SHOWN = "Launcher button shown.",
    LAUNCHER_HIDDEN = "Launcher button hidden.",
    COMMANDS = "Commands: /aiba [show | character | gear | skills | champion | advice | compare | builds | versus | library | reagents | connect | analyze | launcher | settings | support]",
    SETTINGS_NEED_LAM = "Install the LibAddonMenu-2.0 addon to open the settings panel.",
    GAMEPAD_UNSUPPORTED = "The window is not available in gamepad mode yet. Switch to keyboard and mouse mode (Settings > Gameplay > Gamepad Preferred Mode) to use it.",
    FOLLOWUP_SENT = "Your question was sent. Reloading UI; open the Advice tab once the companion has answered.",
    SUPPORT_HIDDEN = "Got it, we won't ask again. The Support tab (/aiba support) is always there if you change your mind. Thanks for using AI Build Advisor!",
    SUPPORT_MAIL_MANUAL = "Open your mailbox and send a mail to %s with the gold you want to give. Thank you!",
    SUPPORT_GIFT_HELP = "In the Crown Store, pick an item, press Gift and enter %s as the recipient. Thank you!",
    SUPPORT_GIFT_MANUAL = "Open the Crown Store from the main menu.",
}
