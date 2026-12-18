-- nekozame-mac: the shortcuts that aren't the window manager's.
--   Cmd          apps: macOS's own Cmd+C/V/X/Q..., plus
--                Cmd+Return terminal, Cmd+E files, Cmd+Shift+E yazi, Cmd+B browser
--   Cmd+Ctrl     windows: AeroSpace (aerospace.toml),
--                or PaperWM (paperwm.lua) once hammerspoon can read macOS 27's
--                spaces: echo paperwm > ~/.config/nekozame/wm
-- Cmd+Shift+/ shows them all.

-- the hs command (the bar uses it)
require("hs.ipc")
if not hs.ipc.cliStatus("/opt/homebrew") then hs.ipc.cliInstall("/opt/homebrew") end

local HERE = debug.getinfo(1, "S").source:match("^@(.*/)")
local f = io.open(os.getenv("HOME") .. "/.config/nekozame/wm")
local WM = f and f:read("l") or "aerospace"
if f then f:close() end

local WIN = { "ctrl", "alt" }
local function bind(mods, key, fn) hs.hotkey.bind(mods, key, fn) end
local function run(cmd, args) hs.task.new(cmd, nil, args or {}):start() end

if WM == "paperwm" then dofile(HERE .. "paperwm.lua") end

-- === workspaces (left Option + 1-9) ===
-- only the left Option: the right one stays free for typing, where Option+number
-- makes characters (@ # | on a Spanish keyboard, € on a British one...). aerospace
-- can't tell the two apart, so this lives here. the number keys go by position,
-- so it's the same on any layout
if WM == "aerospace" then
    local AEROSPACE = "/opt/homebrew/bin/aerospace"
    local NUM = { [18] = 1, [19] = 2, [20] = 3, [21] = 4, [23] = 5, [22] = 6, [26] = 7, [28] = 8, [25] = 9 }
    local LALT, RALT = 0x20, 0x40  -- which Option is down (NX_DEVICELALTKEYMASK, ...RALTKEYMASK)
    -- global, so it isn't garbage collected
    nekozameWorkspaces = hs.eventtap.new({ hs.eventtap.event.types.keyDown }, function(e)
        local n = NUM[e:getKeyCode()]
        if not n then return false end
        local fl = e:getFlags()
        if not fl.alt or fl.cmd or fl.ctrl or fl.fn then return false end
        local raw = e:rawFlags()
        if raw & LALT == 0 or raw & RALT ~= 0 then return false end
        run(AEROSPACE, { fl.shift and "move-node-to-workspace" or "workspace", tostring(n) })
        return true
    end):start()
end

-- === apps (Cmd) ===
local GHOSTTY = "com.mitchellh.ghostty"
local function terminal()
    local app = hs.application.get(GHOSTTY)
    if app then app:selectMenuItem({ "File", "New Window" }) else hs.application.launchOrFocusByBundleID(GHOSTTY) end
end
bind({ "cmd" }, "return", terminal)
bind({ "cmd" }, "e", function() run("/usr/bin/open", { os.getenv("HOME") }) end)        -- Finder
bind({ "cmd", "shift" }, "e", function() run("/usr/bin/open", { "-na", "Ghostty", "--args", "-e", "yazi" }) end)
bind({ "cmd" }, "b", function() hs.application.launchOrFocusByBundleID("app.zen-browser.zen") end)
-- (Cmd+Space spotlight, Cmd+Q quit, Cmd+Tab, Ctrl+Cmd+Q lock, Cmd+Shift+Q log out,
-- Cmd+Option+Esc force quit, Cmd+Shift+3/4/5 screenshots: macOS's own)
-- screenshots on a PC keyboard: Print is F13 on a mac
bind({}, "f13", function() run("/usr/sbin/screencapture", { "-i", "-c" }) end)
bind({ "ctrl" }, "f13", function() run("/usr/sbin/screencapture", { "-c" }) end)
bind({ "alt" }, "f13", function() run("/usr/sbin/screencapture", { "-i", "-w", "-c" }) end)

-- power menu: Ctrl+Option+Delete
local power = hs.chooser.new(function(c)
    if not c then return end
    ({ lock = hs.caffeinate.lockScreen, sleep = hs.caffeinate.systemSleep,
       logout = function() hs.caffeinate.logOut() end,
       restart = function() hs.caffeinate.restartSystem() end,
       shutdown = function() hs.caffeinate.shutdownSystem() end })[c.id]()
end)
power:choices({ { text = "Lock", id = "lock" }, { text = "Sleep", id = "sleep" }, { text = "Log out", id = "logout" },
                { text = "Restart", id = "restart" }, { text = "Shut down", id = "shutdown" } })
bind(WIN, "forwarddelete", function() power:show() end)
bind(WIN, "delete", function() power:show() end)

-- shazam, from the bar: opens control center's music recognition (its button is
-- in the menu bar, under the bar) and presses "recognize music" in it. both are
-- found by their ids, so it works in any language
local function axFind(el, id, depth)
    if el:attributeValue("AXIdentifier") == id then return el end
    if depth > 8 then return nil end
    for _, child in ipairs(el:attributeValue("AXChildren") or {}) do
        local hit = axFind(child, id, depth + 1)
        if hit then return hit end
    end
end
function nekozameShazam()
    local cc = hs.application.get("com.apple.controlcenter")
    if not cc then return end
    local app = hs.axuielement.applicationElement(cc)
    local button = axFind(app, "com.apple.menuextra.musicrecognition", 0)
    if not button then return end
    button:performAction("AXPress")
    hs.timer.doAfter(0.4, function()
        for _, w in ipairs(app:attributeValue("AXWindows") or {}) do
            local listen = axFind(w, "musicrecognition-header-count", 0)
            if listen then listen:performAction("AXPress") return end
        end
    end)
end
hs.urlevent.bind("shazam", nekozameShazam)

-- an app's menus as a pop-up menu (the macOS menu bar is under the bar)
local function menusOf(app)
    local function convert(items, path)
        local out = {}
        for _, it in ipairs(items or {}) do
            local title = it.AXTitle or ""
            if title == "" then
                table.insert(out, { title = "-" })
            else
                local p = { table.unpack(path) }; table.insert(p, title)
                local entry = { title = title, disabled = it.AXEnabled == false }
                local kids = it.AXChildren and it.AXChildren[1]
                if kids and #kids > 0 then entry.menu = convert(kids, p)
                else entry.fn = function() app:selectMenuItem(p) end end
                table.insert(out, entry)
            end
        end
        return out
    end
    return convert(app:getMenuItems(), {})
end
local function popup(menu)
    local m = hs.menubar.new(false)
    m:setMenu(menu)
    m:popupMenu(hs.mouse.absolutePosition(), true)
end

-- the focused app's menus, its own one first (GIMP → Settings and so on). Hammerspoon
-- leaves the Apple menu out of these: it has its own button
function nekozameAppMenu()
    popup(menusOf(hs.application.frontmostApplication()))
end

-- the real Apple menu (About This Mac, System Settings, Recent Items, Force Quit, Sleep,
-- Lock...), read through accessibility. the Option-key versions (Restart without asking,
-- Force Quit <app>, System Information) stay hidden, as in the real one
local function axMenu(menuEl)
    local out, prev = {}, nil
    for _, item in ipairs(menuEl or {}) do
        local title = item:attributeValue("AXTitle") or ""
        local first = title:match("^(%S+)")
        if title == "" then
            if #out > 0 and out[#out].title ~= "-" then table.insert(out, { title = "-" }) end
            prev = nil
        elseif prev and (prev == "About This Mac" or (first == prev:match("^(%S+)") and not title:find("…"))) then
            -- an Option-key version of the one above
        else
            local entry = { title = title, disabled = item:attributeValue("AXEnabled") == false }
            local sub = item[1]
            if sub and sub:attributeValue("AXRole") == "AXMenu" and #sub > 0 then entry.menu = axMenu(sub)
            else entry.fn = function() item:performAction("AXPress") end end
            table.insert(out, entry)
            prev = title
        end
    end
    if out[#out] and out[#out].title == "-" then table.remove(out) end
    return out
end
function nekozameAppleMenu()
    local ax = hs.axuielement.applicationElement(hs.application.frontmostApplication())
    local bar = ax and ax:attributeValue("AXMenuBar")
    local apple = bar and bar[1]
    if apple and apple[1] then popup(axMenu(apple[1])) end
end

-- Tailscale: on or off, the machines (click one to copy its address) and the switch
local tailscale = "/usr/local/bin/tailscale"
function nekozameTailscaleMenu()
    local out = hs.execute(tailscale .. " status --json 2>/dev/null")
    local st = out and hs.json.decode(out) or nil
    local menu = {}
    if not st then
        popup({ { title = "Tailscale isn't running", disabled = true },
                { title = "Open Tailscale", fn = function() hs.application.launchOrFocus("Tailscale") end } })
        return
    end
    local on = st.BackendState == "Running"
    table.insert(menu, { title = on and ("Connected as " .. (st.Self and st.Self.HostName or "?")) or "Disconnected", disabled = true })
    table.insert(menu, { title = "-" })
    local peers = {}
    for _, p in pairs(st.Peer or {}) do table.insert(peers, p) end
    table.sort(peers, function(a, b)
        if a.Online ~= b.Online then return a.Online end
        return a.HostName:lower() < b.HostName:lower()
    end)
    for _, p in ipairs(peers) do
        local ip = p.TailscaleIPs and p.TailscaleIPs[1] or ""
        table.insert(menu, { title = (p.Online and "●  " or "○  ") .. p.HostName, disabled = not on,
            fn = function() hs.pasteboard.setContents(ip); hs.alert.show("copied " .. ip) end })
    end
    table.insert(menu, { title = "-" })
    table.insert(menu, { title = on and "Disconnect" or "Connect", fn = function()
        run(tailscale, { on and "down" or "up" })
        hs.timer.doAfter(2, function() run("/opt/homebrew/bin/sketchybar", { "--trigger", "tailscale_change" }) end)
    end })
    table.insert(menu, { title = "Open Tailscale", fn = function() hs.application.launchOrFocus("Tailscale") end })
    popup(menu)
end

-- AeroSpace's own menu: reload, its config, tiling on and off, quit
function nekozameAerospaceMenu()
    local aero = "/opt/homebrew/bin/aerospace"
    local config = os.getenv("HOME") .. "/.config/aerospace/aerospace.toml"
    popup({
        { title = "Reload config", fn = function() run(aero, { "reload-config" }) end },
        { title = "Open config", fn = function() run("/usr/bin/open", { "-t", config }) end },
        { title = "Tiling on/off", fn = function() run(aero, { "enable", "toggle" }) end },
        { title = "-" },
        { title = "Quit AeroSpace", fn = function()
            local a = hs.application.get("AeroSpace"); if a then a:kill() end
        end },
    })
end

-- the bar steps aside for fullscreen windows (a video, a game): it's drawn over
-- everything so the macOS menu bar never pops out, fullscreen too. it only brings
-- back what it hid, so the tray button's 8 seconds aren't cut short
local barHidden = false
local function fullscreenBar()
    local w = hs.window.focusedWindow()
    -- macOS fullscreen, or a window covering its whole screen (VLC's and many
    -- games' own fullscreen is one of those, not macOS's)
    local full = w ~= nil and w:screen() ~= nil and (w:isFullScreen() or w:frame():equals(w:screen():fullFrame()))
    if full == barHidden then return end
    barHidden = full
    run("/opt/homebrew/bin/sketchybar", { "--bar", "hidden=" .. (full and "on" or "off") })
end
-- a few looks, since apps and macOS's animation take a moment to settle
local function soon() for _, t in ipairs({ 0.2, 0.7, 1.5 }) do hs.timer.doAfter(t, fullscreenBar) end end
nekozameFullscreen = hs.window.filter.new(true)  -- global, so it isn't garbage collected
nekozameFullscreen:subscribe({ hs.window.filter.windowFullscreened, hs.window.filter.windowUnfullscreened,
    hs.window.filter.windowFocused, hs.window.filter.windowCreated, hs.window.filter.windowMoved,
    hs.window.filter.windowDestroyed }, soon)
nekozameSpaces = hs.spaces.watcher.new(soon):start()

-- Steam Remote Play streams: fullscreen on the Dell. the stream keeps the other computer's screen
-- shape (agartha: 2560x1080), which is nearly the Mac's whole screen (2048x858) but wider
-- than the space under the bar, so under the bar it left empty strips at the sides. the
-- Dock is hidden while one is open, and comes back as it was after
local function dockAutohide() return (hs.execute([[osascript -e 'tell application "System Events" to get autohide of dock preferences']]) or ""):match("true") ~= nil end
local function setDockAutohide(on)
    run("/usr/bin/osascript", { "-e", 'tell application "System Events" to set autohide of dock preferences to ' .. tostring(on) })
end
local function placeStream(w)
    if not w or not w:screen() then return end
    if w:isFullScreen() then return end
    -- on the Dell (the main screen); fullscreen once the window has moved
    local dell = hs.screen.find("DELL") or hs.screen.primaryScreen()
    if w:screen():id() == dell:id() then w:setFullScreen(true) return end
    w:moveToScreen(dell, false, true, 0)
    nekozameStreamTimer = hs.timer.doAfter(0.5, function() w:setFullScreen(true) end)
end
nekozameStreams = hs.window.filter.new(false):setAppFilter("steamstreamingclient")
nekozameStreams:subscribe(hs.window.filter.windowCreated, function(w)
    -- what the Dock was, kept across Hammerspoon reloads so it always comes back right
    if hs.settings.get("nekozameDockWas") == nil then
        hs.settings.set("nekozameDockWas", dockAutohide())
        setDockAutohide(true)
    end
    -- once the Dock has gone and the stream's window has settled
    hs.timer.doAfter(1, function() placeStream(w) end)
end)
nekozameStreams:subscribe(hs.window.filter.windowDestroyed, function()
    hs.timer.doAfter(0.5, function()
        if #nekozameStreams:getWindows() > 0 then return end
        local was = hs.settings.get("nekozameDockWas")
        if was ~= nil then setDockAutohide(was); hs.settings.set("nekozameDockWas", nil) end
    end)
end)
nekozamePlaceStream = function() for _, w in ipairs(nekozameStreams:getWindows()) do placeStream(w) end end

-- AeroSpace after an update: brew replaces the app, but the running one stays the old
-- version until it restarts, and an old one with a newer config/CLI gets things wrong
-- (the gaps went missing under the bar). so when the versions differ, it restarts by
-- itself, once nobody's typing, and every window goes back to its workspace
local aero = "/opt/homebrew/bin/aerospace"
local function aerospaceOutdated()
    local out = hs.execute(aero .. " --version 2>&1") or ""
    local client = out:match("client version: (%S+)")
    local server = out:match("server version: (%S+)")
    return client and server and client ~= server
end
function nekozameAerospaceRefresh()
    if not aerospaceOutdated() then return end
    if hs.host.idleTime() < 120 then return end  -- in use: next time
    local places = {}
    for line in (hs.execute(aero .. " list-windows --all --format '%{window-id} %{workspace}'") or ""):gmatch("[^\n]+") do
        local id, ws = line:match("^(%d+) (%S+)")
        if id then places[id] = ws end
    end
    local shown = hs.execute(aero .. " list-workspaces --monitor all --visible") or ""
    local app = hs.application.get("AeroSpace")
    if app then app:kill() end
    hs.timer.doAfter(2, function()
        hs.application.open("AeroSpace")
        hs.timer.doAfter(5, function()
            for id, ws in pairs(places) do
                hs.execute(aero .. " move-node-to-workspace --window-id " .. id .. " " .. ws)
            end
            for ws in shown:gmatch("%S+") do hs.execute(aero .. " workspace " .. ws) end
        end)
    end)
end
nekozameAerospaceTimer = hs.timer.doEvery(30 * 60, nekozameAerospaceRefresh)
nekozameAerospaceWake = hs.caffeinate.watcher.new(function(e)
    if e == hs.caffeinate.watcher.systemDidWake then hs.timer.doAfter(60, nekozameAerospaceRefresh) end
end):start()
hs.timer.doAfter(30, nekozameAerospaceRefresh)

-- all the shortcuts: Cmd+Shift+/
local help = [[
apps: Cmd
  Cmd+C / V / X       copy / paste / cut
  Cmd+Q               quit          Cmd+Space   launcher
  Cmd+Return          terminal      Cmd+B       browser
  Cmd+E / Shift+E     files / yazi
  Ctrl+Cmd+Q          lock          Cmd+Shift+3/4/5  screenshot

windows: Cmd+Ctrl
  arrows              focus         + Shift     move
  F                   fill the screen (+ Shift: macOS fullscreen)
  - / =               narrower / wider      R  even sizes
  Shift+R             tidy up: a clean row of even windows
  [ / ]               join the window left / right
  Option+W            stack like tabs       Option+Space  float
  Option+C            side by side / on top of each other
  Page Up / Down      prev / next workspace
  + Option + arrows   other monitor (+ Shift: take the window)
  Ctrl+Option+Delete  power menu

workspaces: left Option+1-9, + Shift takes the window (right Option types)

mouse: drag an edge to resize (neighbours follow); drag a window, or Ctrl+Cmd+drag it
  from anywhere, and drop it on another to take its place
]]
bind({ "cmd", "shift" }, "/", function() hs.alert.show(help, { textFont = "Hack Nerd Font Mono", textSize = 15,
    fillColor = { hex = "#5a4f6e", alpha = 0.97 }, strokeColor = { hex = "#ffc0e5" }, textColor = { hex = "#ffffff" } }, 10) end)

hs.alert.defaultStyle.fillColor = { hex = "#5a4f6e", alpha = 0.95 }
hs.alert.defaultStyle.strokeColor = { hex = "#ffc0e5" }
