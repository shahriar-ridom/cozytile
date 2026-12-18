-- =============================================================================
-- Rules
-- Hyprland 0.56.1
-- =============================================================================

------------------------------------------------------------
-- Layer Rules (Cozytile shell)
------------------------------------------------------------
-- Namespaces come from WlrLayershell.namespace in the QML. Every shell surface that draws a panel is listed
-- (the desktop clock is not: it sits under windows). Blur is invisible while panels are opaque and is what
-- Settings > Appearance > Frosted glass relies on once they turn translucent. ignore_alpha 0.4 keeps soft
-- shadows (alpha <= 0.38) and fully clear areas out of the blur.

hl.layer_rule({
	name = "cozytile-blur",
	match = { namespace = "^cozytile-(bar|island|launcher|power|updates|wallpaper|audio|logomenu|globalmenu|stats|settings|osd|search|notifications|notification-center|overview|dock|dock-menu|dock-peek)$" },
	blur = true,
	blur_popups = true,
	ignore_alpha = 0.4,
})

hl.layer_rule({
	name = "cozytile-popups",
	match = { namespace = "^cozytile-(launcher|power|updates|wallpaper|audio)$" },
	dim_around = true,
	animation = "popin 90%",
})

hl.layer_rule({
	name = "cozytile-dock",
	match = { namespace = "^cozytile-dock$" },
	animation = "slide bottom",
})

-- the dock's right-click menu (a full-screen click catcher) and window peek animate their cards in QML
hl.layer_rule({
	name = "cozytile-dock-menu",
	match = { namespace = "^cozytile-dock-(menu|peek)$" },
	no_anim = true,
})

-- screenshots (scripts/screenshot.sh): slurp's selection overlay must vanish at once, or its fade-out
-- border ends up in the grim capture that follows
hl.layer_rule({
	name = "no_anim_selection",
	match = { namespace = "selection" },
	no_anim = true,
})

hl.layer_rule({
	name = "no_anim_hyprpicker",
	match = { namespace = "hyprpicker" },
	no_anim = true,
})

------------------------------------------------------------
-- Floating Terminal (window opacity is part of Frosted glass: config/frost.lua)
------------------------------------------------------------

hl.window_rule({
	name = "floating-terminal",

	match = {
		-- Kitty uses --class as the Wayland app-id.
		class = "^kitty-floating$",
	},

	float = true,
	center = true,
	size = "1100 700",
})

------------------------------------------------------------
-- Luma file Manager
------------------------------------------------------------

hl.window_rule({
	name = "luma",

	match = {
		-- Hyprland matches the whole class, which is the app id "dev.ridom.Luma".
		class = ".*[Ll]uma",
	},

	float = true,
	center = true,
	size = "1260 730",
})

------------------------------------------------------------
-- Satty (screenshot editor, scripts/screenshot.sh)
------------------------------------------------------------

hl.window_rule({
	name = "satty",

	match = {
		-- the app id changed from com.gabm.satty to org.satty.satty in newer releases
		class = "^(com\\.gabm\\.satty|org\\.satty\\.satty)$",
	},

	float = true,
	center = true,
})

------------------------------------------------------------
-- File Operation Progress
------------------------------------------------------------

hl.window_rule({
	name = "file-progress",

	match = {
		title = "^File Operation Progress$",
	},

	float = true,
	center = true,
})

------------------------------------------------------------
-- Skyrim
------------------------------------------------------------

hl.window_rule({
	name = "skyrim",

	match = {
		class = "^Skyrim$",
	},

	float = true,
	border_size = 0,
	immediate = true,
})
