/* See LICENSE file for copyright and license details. */
#include <X11/XF86keysym.h>

/* key definitions */
#define MODKEY Mod4Mask

#define TAGKEYS(KEY,TAG) \
	{ MODKEY,                       KEY,      view,           {.ui = 1 << TAG} }, \
	{ MODKEY|ControlMask,           KEY,      toggleview,     {.ui = 1 << TAG} }, \
	{ MODKEY|ShiftMask,             KEY,      tag,            {.ui = 1 << TAG} }, \
	{ MODKEY|ControlMask|ShiftMask, KEY,      toggletag,      {.ui = 1 << TAG} },

/* helper for spawning shell commands in the pre dwm-5.0 fashion */
#define SHCMD(cmd) { .v = (const char*[]){ "/bin/sh", "-c", cmd, NULL } }

//TYPE							NAME					VALUE {CONTENT}

static const char 				*ipcsockpath 			= "/tmp/dwm.sock";

/* appearance */
static const unsigned int 		borderpx  				= 4;        /* border pixel of windows */
static const unsigned int 		gappx     				= 12;       /* gaps between windows */
static const unsigned int 		snap      				= 32;       /* snap pixel */
static const unsigned int 		systraypinning 			= 0;   		/* 0: sloppy systray follows selected monitor, >0: pin systray to monitor X */
static const unsigned int 		systrayonleft 			= 0;        /* 0: systray in the right corner, >0: systray on left of status text */
static const unsigned int 		systrayspacing 			= 2;        /* systray spacing */
static const int 				systraypinningfailfirst	= 1;        /* 1: if pinning fails, display systray on the first monitor, False: display systray on the last monitor*/
static const int 				showsystray        		= 1;        /* 0 means no systray */
static const int 				showbar            		= 1;        /* 0 means no bar */
static const int 				topbar             		= 1;        /* 0 means bottom bar */
static const int 				vertpad            		= 10;       /* vertical padding of bar */
static const int 				sidepad            		= 12;       /* horizontal padding of bar */

/* Quickshell bar */
static const int 				quickbar           		= 1;        /* 1: hide dwm's bar + systray and let an external Quickshell bar own the screen edge */
static const int 				quickbarsize       		= 0;        /* 0: reserve space from the bar window's _NET_WM_STRUT(_PARTIAL); >0: reserve this many px on the topbar edge instead */
static const char 				*quickbarclass     		= "quickshell"; /* windows whose WM_CLASS contains this (case-insensitive) are never managed/tiled */

/* Fonts */
static const char 				*fonts[]          		= { 		
															"JetBrainsMonoNL NFP:style=Bold:size=14:antialias=true:hinting=true:hintstyle=hintfull",
															"Symbola:size=14:style=Bold:antialias=true:autohint=true",
															"Noto Sans Arabic:size=14:style=Bold" };

static const char 				dmenufont[]       		= "JetBrainsMonoNL NFP:style=Bold:size=13";

/* Default colors */

static const char 				col_gray1[]       		= "#222222";
static const char 				col_gray2[]       		= "#444444";
static const char 				col_gray3[]       		= "#bbbbbb";
static const char 				col_gray4[]       		= "#eeeeee";
static const char 				col_cyan[]        		= "#005577";


/* Dracula palette */

static const char               col_dracula0[]  		= "#282A36";  // Background
static const char               col_dracula1[]  		= "#44475A";  // Selection / alternate background
static const char               col_dracula2[]  		= "#6272A4";  // Current line / border / accent
static const char               col_dracula3[]  		= "#6272A4";  // Comment / disabled text

static const char               col_dracula4[]  		= "#F8F8F2";  // Main foreground
static const char               col_dracula5[]  		= "#FFFFFF";  // Bright foreground (selected)
static const char               col_dracula6[]  		= "#8BE9FD";  // Cyan
static const char               col_dracula7[]  		= "#BD93F9";  // Purple (primary accent)

static const char               col_dracula8[]  		= "#FF5555";  // Red (error / urgent)
static const char               col_dracula9[]  		= "#FFB86C";  // Orange (warning / title)
static const char               col_dracula10[] 		= "#F1FA8C";  // Yellow (attention)
static const char               col_dracula11[] 		= "#50FA7B";  // Green (success)
static const char               col_dracula12[] 		= "#FF79C6";  // Pink (special)
static const char               col_dracula13[] 		= "#FFB86C";  // Title / highlight orange


/* Vimix Dark Doder palette */

static const char               col_vimix0[]            = "#2C2E33";  // Background (Window/View)
static const char               col_vimix1[]            = "#363840";  // Alternate background
static const char               col_vimix2[]            = "#454850";  // Unfocused border / divider
static const char               col_vimix3[]            = "#999999";  // Disabled / inactive text
static const char               col_vimix4[]            = "#EAEAEA";  // Main foreground
static const char               col_vimix5[]            = "#FFFFFF";  // Strong foreground (titles)
static const char               col_vimix6[]            = "#4285F4";  // Primary accent (KDE blue)
static const char               col_vimix7[]            = "#82A8F8";  // Hover / lighter blue
static const char               col_vimix8[]            = "#BF0303";  // Red (error / urgent)
static const char               col_vimix9[]            = "#B08000";  // Amber (warning)
static const char               col_vimix10[]           = "#FFD700";  // Yellow (attention)
static const char               col_vimix11[]           = "#006E28";  // Green (success)
static const char               col_vimix12[]           = "#54575F";  // Dark neutral (borders/text)

/* Active colors mapping */

static const char 				*colors[][3] 			= {

    /* 									fg          bg          border   */

	[SchemeNorm]        		= { col_vimix7,  col_vimix0,  col_vimix2 },  // unfocused
	[SchemeTitle]       		= { col_vimix6,  col_vimix0,  col_vimix2 },  // title text
	[SchemeSel]         		= { col_vimix6,  col_vimix3,  col_vimix6 },  // focused
	[SchemeTag]         		= { col_vimix7,  col_vimix0,  col_vimix2 },  // normal tag
	[SchemeTagSel]      		= { col_vimix1,  col_vimix6,  col_vimix6 },  // selected tag
	[SchemeTagUrg]      		= { col_vimix7,  col_vimix8,  col_vimix8 },  // urgent
	[SchemeTagEmpty]    		= { col_vimix3,  col_vimix0,  col_vimix2 },  // empty tag
	[SchemeTagUnderline]    	= { col_vimix6,  col_vimix0,  col_vimix6 },  // tag underline
	[SchemeTagUrgUnderline] 	= { col_vimix8,  col_vimix0,  col_vimix8 },  // tag underline urgent
	[SchemeTagUnderlineSel] 	= { col_vimix6,  col_vimix0,  col_vimix5 }, // tag underline selected
};

/* Autostart */

static const char *const 		autostart[] 			= {

	"/bin/sh", "-c", "\"$HOME/.config/dwm/start.sh\"", NULL,
    NULL
	
};

/* Tagging */

static const char 				*tags[] 				= { "󰾔", "󰐤", "󰉌", "󰇟", "󰏬","󰎄", "󰍦", "󱃖", "", "󰴃" };
static const char 				*tags2[] 				= { "󰎤", "󰎧", "󰎪", "󰎭", "󰎱","󰎳", "󰎶", "󰎹", "󰎼", "󰽽" };
static const int 				mytags					= 10;

/* Underline tag*/

static const unsigned int 		ulinestroke				= 2;	/* thickness / height of the underline */
static const unsigned int 		ulinevoffset			= 0;	/* how far above the bottom of the bar the line should appear */

/* Window scaling */

static const float 				mfact     				= 0.50; /* factor of master area size [0.05..0.95] */
static const int 				resizehints 			= 0;    /* 1 means respect size hints in tiled resizals */
static const int 				lockfullscreen 			= 1; /* 1 will force focus on the fullscreen window */
static const int 				refreshrate 			= 120;  /* refresh rate (per second) for client move/resize */
/* Master area */

static const int 				nmaster     			= 1;    /* number of clients in master area */
static const int 				nmastermax  			= 6;    /* upper limit for incnmaster, tile-only */

/* Focus window */

static const int 				focusonwheel       		= 0; //O means false (no focus on mouse hover)


/* Layouts */

static const Layout 			layouts[] 				= {
	
    /* symbol  arrange function */
    {	"[󰕴]",	dwindle		},   /* first entry is default */
    {	"[󰜩]",	tile		},    
    {	"[󰹞]",	monocle		},
    {	"[󰕰]", NULL		},   /* no layout function means floating behavior */
    {	"[󰕮]",	spiral		},
    {   "[󰕭]", i3layout    },   /* i3 style layout */
};

/* Commands */

static char 					dmenumon[2] 			= "0"; /* component of dmenucmd, manipulated in spawn() */
static const char 				*dmenucmd[] 			= { "dmenu_run", "-m",
															dmenumon,
															"-fn",
															dmenufont,
															"-nb",
															col_gray1,
															"-nf",
															col_gray3,
															"-sb",
															col_cyan,
															"-sf",
															col_gray4,
															NULL };

static const char 				*termcmd[]  			= { "st", NULL };
static const char 				*termcmd2[]  			= { "ghostty", NULL };
static const char 				*termcmd3[]  			= { "xfce4-terminal", NULL };

static const char 				scratchpadname[] 		= "scratch Term";
static const char 				*scratchpadcmd[] 		= { "st", "-t", scratchpadname, "-g", "120x34", NULL };

/* scratchpads */
static const char 				scratchpad2name[] 		= "Hotkeys";
static const char 				*scratchpad2cmd[] 		= { "st", "-t", scratchpad2name, "-g", "120x34", "-e", "/home/marwa/.config/dwm/hotkeys/hotkeys.py", NULL };

static const char 				scratchpad3name[] 		= "Files";
static const char 				*scratchpad3cmd[] 		= { "st", "-t", scratchpad3name, "-g", "120x34", "-e", "spf", NULL };

static const char 				scratchpad4name[] 		= "Browsers";
static const char 				*scratchpad4cmd[] 		= { "st", "-t", scratchpad4name, "-g", "120x34", "-e", "/home/marwa/.config/dwm/browsers.py", NULL };

static const char 				scratchpad5name[] 		= "Bluetooth";
static const char 				*scratchpad5cmd[] 		= { "st", "-t", scratchpad5name, "-g", "120x34", "-e", "/home/marwa/.config/dwm/btui.py", NULL };

static const char 				scratchpad6name[] 		= "Emoji";
static const char 				*scratchpad6cmd[] 		= { "st", "-t", scratchpad6name, "-g", "120x34", "-e", "/home/marwa/.config/dwm/emoji_tui.py", NULL };

static const char 				scratchpad7name[] 		= "KDECONNECT";
static const char 				*scratchpad7cmd[] 		= { "st", "-t", scratchpad7name, "-g", "120x34", "-e", "/home/marwa/.config/dwm/kdc.py", NULL };

/* all scratchpads: window title to match + command that launches it */
static const Scratchpad 		scratchpads[] 			= {
														{ scratchpadname,  scratchpadcmd  },
														{ scratchpad2name, scratchpad2cmd },
														{ scratchpad3name, scratchpad3cmd },
														{ scratchpad4name, scratchpad4cmd },
														{ scratchpad5name, scratchpad5cmd },
														{ scratchpad6name, scratchpad6cmd },
														{ scratchpad7name, scratchpad7cmd },
};

/* Window rules*/

static const Rule 				rules[] 				= {

	/* class                                  	instance   title   tags mask   isfloating   monitor */

	{ "MEGAsync",                              	NULL, 		NULL, 	0, 			1, 			-1 },

	/* tag 0 */

	{ "firefox",                              	NULL, 		NULL, 	1 << 0, 	0, 			-1 },
	{ "zen",                                  	NULL,  		NULL, 	1 << 0,  	0, 			-1 },
	{ "Google-chrome",                        	NULL,  		NULL, 	1 << 0,  	0,  		-1 },
	{ "Vivaldi-stable",                       	NULL,  		NULL,  	1 << 0,  	0, 			-1 },
	{ "Brave-origin-nightly",                   NULL,  		NULL,  	1 << 0,  	0, 			-1 },

	/* tag 1 */

	{ "Xfce4-terminal",                       	NULL,  		NULL,  	1 << 1, 	0, 			-1 },
	{ "XTerm",                                	NULL,  		NULL,  	1 << 1,  	0, 			-1 },
	{ "st-256color",                            NULL,  		NULL,  	1 << 1,  	0, 			-1 },
	{ "com.mitchellh.ghostty",                  NULL,  		NULL,  	1 << 1,  	0, 			-1 },
	{ "kitty",                                	NULL,  		NULL,  	1 << 1,  	0, 			-1 },
	{ "stterm",                                	NULL,  		NULL,  	1 << 1,  	0, 			-1 },

	/* tag 2 */

	{ "Thunar",                               	NULL,  		NULL,  	1 << 2, 	0, 			-1 },
	{ "com.tui.spf",                            NULL,  		NULL,  	1 << 2, 	0, 			-1 },

	/* tag 3 */

	{ "Gimp",                                 	NULL,  		NULL,  	1 << 3, 	0, 			-1 },
	{ "ai.storyteller.photocraft",              NULL,  		NULL,  	1 << 3, 	0, 			-1 },

	/* tag 4 */

	{ "obsidian",                             	NULL,  		NULL,  	1 << 4, 	0, 			-1 },
	{ "marknote",	                    		NULL,  		NULL,  	1 << 4, 	0, 			-1 },
	{ "MGlow",		                    		NULL,  		NULL,  	1 << 4, 	0, 			-1 },

	/* tag 5 */

	{ "Spotify",                              	NULL,  		NULL,  	1 << 5, 	0, 			-1 },

	/* tag 6 */

	{ "TelegramDesktop",                      	NULL,  		NULL,  	1 << 6, 	0, 			-1 },
	{ "org.signal.Signal",                      NULL,  		NULL,  	1 << 6, 	0, 			-1 },

	/* tag 7 */
	
	{ "com.microsoft.VSCode",                   NULL,  		NULL,  	1 << 7, 	0, 			-1 },
	{ "Xed",                                  	NULL,  		NULL,  	1 << 7, 	0, 			-1 },
	{ "Mousepad",                               NULL,  		NULL,  	1 << 7, 	0, 			-1 },
	{ "com.tui.micro",                          NULL,  		NULL,  	1 << 7, 	0, 			-1 },
	{ "com.tui.nvim",                           NULL,  		NULL,  	1 << 7, 	0, 			-1 },
	{ "kate",		                            NULL,  		NULL,  	1 << 7, 	0, 			-1 },

	/* tag 8 */

	{ "FreeTube",                             	NULL,  		NULL,  	1 << 8, 	0, 			-1 },
	{ "freetube",                             	NULL,  		NULL,  	1 << 8, 	0, 			-1 },
	{ "io.github.celluloid_player.Celluloid", 	NULL,  		NULL,  	1 << 8, 	0, 			-1 },
	{ "mpv",                                  	NULL,  		NULL,  	1 << 8, 	0, 			-1 },
	{ "vlc",                                  	NULL,  		NULL,  	1 << 8, 	0, 			-1 },

	/* tag 9 */

	{ "Org.gnome.Evolution",                  	NULL,  		NULL,  	1 << 9, 	0, 			-1 },
	{ "Geary",                  				NULL,  		NULL,  	1 << 9, 	0, 			-1 },
	{ "gnome-calendar",                       	NULL,  		NULL,  	1 << 9, 	0, 			-1 },
	{ "com.tui.cal",                       		NULL,  		NULL,  	1 << 9, 	0, 			-1 },
};

/* IPC Commands */

static IPCCommand 				ipccommands[] 			= {

  IPCCOMMAND(  view,                1,      {ARG_TYPE_UINT}   ),
  IPCCOMMAND(  toggleview,          1,      {ARG_TYPE_UINT}   ),
  IPCCOMMAND(  tag,                 1,      {ARG_TYPE_UINT}   ),
  IPCCOMMAND(  toggletag,           1,      {ARG_TYPE_UINT}   ),
  IPCCOMMAND(  tagmon,              1,      {ARG_TYPE_UINT}   ),
  IPCCOMMAND(  focusmon,            1,      {ARG_TYPE_SINT}   ),
  IPCCOMMAND(  focusstack,          1,      {ARG_TYPE_SINT}   ),
  IPCCOMMAND(  zoom,                1,      {ARG_TYPE_NONE}   ),
  IPCCOMMAND(  incnmaster,          1,      {ARG_TYPE_SINT}   ),
  IPCCOMMAND(  killclient,          1,      {ARG_TYPE_SINT}   ),
  IPCCOMMAND(  togglefloating,      1,      {ARG_TYPE_NONE}   ),
  IPCCOMMAND(  setmfact,            1,      {ARG_TYPE_FLOAT}  ),
  IPCCOMMAND(  setlayoutsafe,       1,      {ARG_TYPE_PTR}    ),
  IPCCOMMAND(  quit,                1,      {ARG_TYPE_NONE}   ),
  IPCCOMMAND(  shiftview,           1,      {ARG_TYPE_SINT}   ),
  IPCCOMMAND(  shifttag,            1,      {ARG_TYPE_SINT}   )
  
};

/* Keys combinitions */

static const Key 				keys[] 					= {

	/* modifier                     key        function        	argument */

	{ MODKEY,             			XK_Return, spawn,          	{.v = termcmd } },
	{ MODKEY|ControlMask,           XK_Return, togglescratch,   {.v = scratchpadcmd } },
	{ MODKEY|ControlMask,           XK_a,  	   togglescratch,   {.v = scratchpad2cmd } },
	{ MODKEY|ShiftMask,             XK_Return, spawn,          	{.v = termcmd2 } },
	{ MODKEY|Mod1Mask,             	XK_Return, spawn,          	{.v = termcmd3 } },
	{ MODKEY, 			            XK_r,      togglebar,      	{0} },

	{ MODKEY,                       XK_Left,   shiftview,      	{.i = -1 } },
	{ MODKEY,                       XK_Right,  shiftview,      	{.i = +1 } },
	{ MODKEY|ShiftMask,             XK_Right,  shifttag,        { .i = +1 } },
    { MODKEY|ShiftMask,             XK_Left,   shifttag,        { .i = -1 } },

	{ MODKEY,                       XK_j,      focusstack,     	{.i = +1 } },
	{ MODKEY,                       XK_k,      focusstack,     	{.i = -1 } },

	{ MODKEY,                       XK_h,      setmfact,       	{.f = -0.05} },
	{ MODKEY,                       XK_g,      setmfact,       	{.f = +0.05} },

	{ MODKEY,			            XK_s,      rotatestack,     {.i = -1 } },
	{ MODKEY,             			XK_d,      rotatestack,     {.i = +1 } },

	{ MODKEY|ControlMask, 			XK_j, 	   incnmaster,		{.i = +1 } },
	{ MODKEY|ControlMask, 			XK_k,      incnmaster, 		{.i = -1 } },

	{ MODKEY|ControlMask, 			XK_h, 	   aspectresize, 	{.i = -24 } },
	{ MODKEY|ControlMask, 			XK_l,      aspectresize, 	{.i = +24 } },

	{ MODKEY,                       XK_Tab,    view,           	{0} },

	{ MODKEY|Mod1Mask,              XK_c,      killclient,     	{0} },

	{ MODKEY|Mod1Mask,              XK_s,      setlayout,      	{.v = &layouts[0]} },
	{ MODKEY|Mod1Mask,              XK_d,      setlayout,      	{.v = &layouts[1]} },
	{ MODKEY|Mod1Mask,              XK_f,      setlayout,      	{.v = &layouts[2]} },
	{ MODKEY|Mod1Mask,              XK_m,      setlayout,      	{.v = &layouts[3]} },
	{ MODKEY|Mod1Mask,              XK_o,      setlayout,       {.v = &layouts[4]} },
	{ MODKEY|Mod1Mask,              XK_i,      setlayout,       {.v = &layouts[5]} },

	{ MODKEY|ShiftMask,             XK_space,  togglefloating, 	{0} },

	{ 0,                            XK_F1,     view,          	{.i = 1 << 0} },
    { 0,                            XK_F2,     view,          	{.i = 1 << 1} },
    { 0,                            XK_F3,     view,          	{.i = 1 << 2} },
    { 0,                            XK_F4,     view,          	{.i = 1 << 3} },
    { 0,                            XK_F5,     view,          	{.i = 1 << 4} },
    { 0,                            XK_F6,     view,          	{.i = 1 << 5} },
    { 0,                            XK_F7,     view,          	{.i = 1 << 6} },
    { 0,                            XK_F8,     view,          	{.i = 1 << 7} },
    { 0,                            XK_F9,     view,          	{.i = 1 << 8} },
	{ 0,                            XK_F10,    view,          	{.i = 1 << 9} },

	{ 0,             				XK_Print,  spawn,          	SHCMD("flameshot gui") },

    { ShiftMask,             		XK_F1,      tag,        	{.ui = 1 << 0} },
    { ShiftMask,             		XK_F2,      tag,        	{.ui = 1 << 1} },
    { ShiftMask,             		XK_F3,      tag,        	{.ui = 1 << 2} },
    { ShiftMask,           			XK_F4,      tag,        	{.ui = 1 << 3} },
    { ShiftMask,           			XK_F5,      tag,        	{.ui = 1 << 4} },
    { ShiftMask,           			XK_F6,      tag,        	{.ui = 1 << 5} },
    { ShiftMask,           			XK_F7,      tag,        	{.ui = 1 << 6} },
    { ShiftMask,           			XK_F8,      tag,        	{.ui = 1 << 7} },
    { ShiftMask,           			XK_F9,      tag,        	{.ui = 1 << 8} },
	{ ShiftMask,           			XK_F10,     tag,        	{.ui = 1 << 9} },

    { MODKEY|ShiftMask,             XK_r,      spawn,          	SHCMD("~/.config/dwm/gamma.sh") },
	{ MODKEY,             			XK_l,      spawn,          	SHCMD("~/.config/rofi/powermenu/type-2/powermenu.sh") },
	/* optional: the victoria-shell power menu instead of rofi
	{ MODKEY,             			XK_l,      spawn,          	SHCMD("qs -c victoria-shell ipc call power toggle") }, */
	{ MODKEY,             			XK_q,      spawn,          	SHCMD("~/.config/rofi/launchers/type-1/launcher.sh") },
	/* optional: the victoria-shell launcher instead of rofi
	{ MODKEY,             			XK_q,      spawn,          	SHCMD("qs -c victoria-shell ipc call launcher toggle") }, */
	{ MODKEY,             			XK_w,      spawn,          	SHCMD("brave-origin") },
	{ MODKEY|ControlMask,       	XK_w,      togglescratch,   {.v = scratchpad4cmd } },
	{ MODKEY,             			XK_e,      spawn,          	SHCMD("~/.config/dwm/files.sh") },
	{ MODKEY|ShiftMask,             XK_e,      spawn,          	SHCMD("thunar ~") },
	{ MODKEY|ControlMask,           XK_e,      togglescratch,   {.v = scratchpad3cmd } },
	{ MODKEY,             			XK_y,      spawn,          	SHCMD("~/.config/dwm/switch.sh") },
	{ MODKEY|ShiftMask,             XK_y,      spawn,          	SHCMD("~/.config/dwm/killbar.sh") },
	{ MODKEY,             			XK_b,      spawn,          	SHCMD("st -c MGlow -e glow ~/MEGA/Marwa/") },
	{ MODKEY|ShiftMask,             XK_b,      spawn,          	SHCMD("obsidian") },
	{ MODKEY|ControlMask,           XK_z,      togglescratch,   {.v = scratchpad6cmd } },
	{ MODKEY|ControlMask,           XK_i,      togglescratch,   {.v = scratchpad7cmd } },
	{ MODKEY|ControlMask,           XK_o,      togglescratch,   {.v = scratchpad5cmd } },
	{ MODKEY,             			XK_v,      spawn,          	SHCMD("~/.config/dwm/yt.sh") },
	{ MODKEY|ShiftMask,             XK_v,      spawn,          	SHCMD("pavucontrol-qt") },
	{ MODKEY,             			XK_x,      spawn,          	SHCMD("~/.config/dwm/nvim.sh") },
	{ MODKEY|ControlMask,           XK_x,      spawn,          	SHCMD("xed") },
	{ MODKEY|ShiftMask,             XK_x, 	   spawn,          	SHCMD("~/.config/dwm/edit.sh") },
	{ MODKEY,             			XK_u,      spawn,          	SHCMD("code --password-store=gnome-libsecret") },
	{ MODKEY,             			XK_n,      spawn,          	SHCMD("~/.config/dwm/ocr.sh") },
	{ MODKEY|ShiftMask,             XK_u, 	   spawn,          	SHCMD("~/.config/dwm/cal.sh") },
	
	{ 0,			XF86XK_AudioLowerVolume,   spawn,			SHCMD("qs -c victoria-shell ipc call audio down || pactl set-sink-volume @DEFAULT_SINK@ -5%") },
	{ 0,			XF86XK_AudioRaiseVolume,   spawn, 			SHCMD("qs -c victoria-shell ipc call audio up || pactl set-sink-volume @DEFAULT_SINK@ +5%") },
	{ 0,			XF86XK_MonBrightnessUp,    spawn,			SHCMD("qs -c victoria-shell ipc call brightness up || brightnessctl set +5%") },
	{ 0,			XF86XK_MonBrightnessDown,  spawn,			SHCMD("qs -c victoria-shell ipc call brightness down || brightnessctl set 5%-") },
	{ 0,			XF86XK_AudioMute,          spawn,			SHCMD("qs -c victoria-shell ipc call audio mute || pactl set-sink-mute @DEFAULT_SINK@ toggle") },
	{ 0,			XF86XK_AudioMicMute,       spawn,			SHCMD("qs -c victoria-shell ipc call audio micmute || pactl set-source-mute @DEFAULT_SOURCE@ toggle") },
};

/* Button definitions */

// click can be ClkTagBar, ClkLtSymbol, ClkStatusText, ClkWinTitle, ClkClientWin, or ClkRootWin

static const Button 			buttons[] 				= {

	/* click                event mask      button          function        argument */
	
	{ ClkLtSymbol,          0,              Button1,        setlayout,      {0} },
	{ ClkLtSymbol,          0,              Button3,        setlayout,      {.v = &layouts[2]} },
	{ ClkWinTitle,          0,              Button2,        zoom,           {0} },
	{ ClkStatusText,        0,              Button2,        spawn,          {.v = termcmd } },
	{ ClkClientWin,         MODKEY,         Button1,        movemouse,      {0} },
	{ ClkClientWin,         MODKEY,         Button2,        togglefloating, {0} },
	{ ClkClientWin,         MODKEY,         Button3,        resizemouse,    {0} },
	{ ClkClientWin,         MODKEY,         Button4,        shiftview,    	{.i = -1 } },
	{ ClkClientWin,         MODKEY,         Button5,        shiftview,    	{.i = +1 } },
	{ ClkRootWin,         	MODKEY,         Button4,        shiftview,    	{.i = -1 } },
	{ ClkRootWin,         	MODKEY,         Button5,        shiftview,    	{.i = +1 } },
	{ ClkTagBar,            0,              Button1,        view,           {0} },
	{ ClkTagBar,            0,              Button3,        toggleview,     {0} },
	{ ClkTagBar,            MODKEY,         Button1,        tag,            {0} },
	{ ClkTagBar,            MODKEY,         Button3,        toggletag,      {0} },
};
