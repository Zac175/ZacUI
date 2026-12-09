-- ============================================================
-- UIF_Undo - UNDO FOR THE SETTINGS WINDOW (2026-12-06, Zac: "do all of it"
-- after the side by side with EllesmereUI, whose settings can be taken back
-- with Ctrl+Z and ZacUI's could not).
-- Part of ZacUI; load order is set by the TOC (after every framework file
-- that makes a control, before every page).
--
-- HOW. The settings pages make their controls through five factories:
-- UI.Checkbox / UI.Toggle, UI.Slider, UI.Dropdown, UI.ColorPicker and
-- UI.EditBox. Each is wrapped here: when a control made INSIDE THE SETTINGS
-- WINDOW (UI.InSettings() while it is built) is changed by hand, the change
-- is kept as a step - the control's own setter, with the value it had and
-- the value it got. Undo calls that setter with the old value, Redo with the
-- new one, and the page is drawn again. Nothing is saved: the steps live in
-- memory, the last STEPS of them, until the next reload.
--
-- WHAT IS A STEP. One change of one control. A slider being dragged and a
-- colour being picked fire many times in a row: those are one step (same
-- control, less than MERGE seconds apart), back to the value from before
-- the drag. A dropdown is a step only when it can say what it showed before
-- (selectedValue); a text box only when it held something (a box you type a
-- new name into and press Enter is not a setting being changed).
--
-- NOT COVERED: buttons (Remove, Reset, Add), drags on a preview, Edit Mode
-- (it has its own undo), and anything changed while a step is being played
-- back. A control outside the settings window is never touched: its
-- callbacks are handed on exactly as given.
--
--   ns.SettingsUndo.Undo() / .Redo()      true when a step was played
--   .CanUndo() / .CanRedo()               is there one
--   .Peek() / .PeekRedo()                 the name of the next one
--   .OnChange(fn)                         told whenever the two lists change
--   .Clear()
-- ============================================================
local ADDON, ns = ...
local UI = ns.UI
if not UI then return end

local U = { STEPS = 30, MERGE = 1.0 }
ns.SettingsUndo = U

local steps, redos = {}, {}
local playing = false
local listeners = {}

local function Now() return (GetTime and GetTime()) or 0 end
local function Tell()
    for _, fn in ipairs(listeners) do pcall(fn) end
end
function U.OnChange(fn) if type(fn) == "function" then listeners[#listeners + 1] = fn end end

-- a new step, or one more move of the control the last step is about
local function Push(key, label, undo, redo)
    if playing then return end
    local last = steps[#steps]
    local now = Now()
    if key and last and last.key == key and (now - last.at) < U.MERGE then
        last.redo, last.at = redo, now
    else
        steps[#steps + 1] = { key = key, label = label, undo = undo, redo = redo, at = now }
        while #steps > U.STEPS do table.remove(steps, 1) end
    end
    for i = #redos, 1, -1 do redos[i] = nil end
    Tell()
end
U.Push = Push

local function Play(from, to, which)
    local step = from[#from]
    if not step then return false end
    from[#from] = nil
    playing = true
    local ok, err = pcall(step[which])
    playing = false
    step.at = 0                         -- (a change right after it is a step of its own)
    to[#to + 1] = step
    if not ok and ns.Debug then pcall(ns.Debug, "settings undo: " .. tostring(err)) end
    if ns.RefreshConfig then pcall(ns.RefreshConfig) end
    Tell()
    return true
end
function U.Undo() return Play(steps, redos, "undo") end
function U.Redo() return Play(redos, steps, "redo") end
function U.CanUndo() return #steps > 0 end
function U.CanRedo() return #redos > 0 end
function U.Peek() local s = steps[#steps] return s and s.label or nil end
function U.PeekRedo() local s = redos[#redos] return s and s.label or nil end
function U.Count() return #steps, #redos end
function U.Clear()
    for i = #steps, 1, -1 do steps[i] = nil end
    for i = #redos, 1, -1 do redos[i] = nil end
    Tell()
end
function U.Playing() return playing end

local function Name(label, fallback)
    if type(label) == "string" and label:find("%S") then return label end
    return fallback
end
local function InWindow() return UI.InSettings and UI.InSettings() end

-- ------------------------------------------------------------
-- Ticks and switches: the old value is the other one
-- ------------------------------------------------------------
local function WrapTick(orig)
    return function(parent, label, checked, onToggle, opts)
        if not InWindow() or type(onToggle) ~= "function" or (type(opts) == "table" and opts.noUndo) then
            return orig(parent, label, checked, onToggle, opts)
        end
        local key = {}
        local what = Name(label, "a tick")
        return orig(parent, label, checked, function(v, ...)
            local now = v and true or false
            onToggle(v, ...)
            Push(key, what, function() onToggle(not now) end, function() onToggle(now) end)
        end, opts)
    end
end

-- ------------------------------------------------------------
-- Sliders: a drag is one step, back to where it started
-- ------------------------------------------------------------
local function WrapSlider(orig)
    return function(parent, opts)
        if not InWindow() or type(opts) ~= "table" or type(opts.onChange) ~= "function" or opts.noUndo or opts._zUndo then
            return orig(parent, opts)
        end
        opts._zUndo = true
        local set = opts.onChange
        local key = {}
        local cur = opts.value
        local what = Name(opts.label, "a slider")
        opts.onChange = function(v, ...)
            local old = cur
            cur = v
            set(v, ...)
            if old ~= nil and old ~= v then
                Push(key, what, function() cur = old set(old) end, function() cur = v set(v) end)
            end
        end
        return orig(parent, opts)
    end
end

-- ------------------------------------------------------------
-- Dropdowns: only one that can say what it showed
-- ------------------------------------------------------------
local function WrapDropdown(orig)
    return function(parent, opts)
        if not InWindow() or type(opts) ~= "table" or type(opts.onSelect) ~= "function"
            or type(opts.selectedValue) ~= "function" or opts.noUndo or opts._zUndo then
            return orig(parent, opts)
        end
        opts._zUndo = true
        local pick, shown = opts.onSelect, opts.selectedValue
        local key = {}
        local what = Name(opts.label, "a choice")
        opts.onSelect = function(v, ...)
            local ok, old = pcall(shown)
            pick(v, ...)
            if ok and old ~= nil and old ~= v then
                Push(key, what, function() pick(old) end, function() pick(v) end)
            end
        end
        return orig(parent, opts)
    end
end

-- ------------------------------------------------------------
-- Colours: a pick is one step
-- ------------------------------------------------------------
local function WrapColour(orig)
    return function(parent, opts)
        if not InWindow() or type(opts) ~= "table" or type(opts.set) ~= "function" or type(opts.get) ~= "function"
            or opts.noUndo or opts._zUndo then
            return orig(parent, opts)
        end
        opts._zUndo = true
        local set, get = opts.set, opts.get
        local key = {}
        local what = Name(opts.label, "a colour")
        opts.set = function(r, g, b, a, ...)
            local ok, r0, g0, b0, a0 = pcall(get)
            set(r, g, b, a, ...)
            if ok and r0 ~= nil and r ~= nil and (r0 ~= r or g0 ~= g or b0 ~= b or a0 ~= a) then
                Push(key, what, function() set(r0, g0, b0, a0) end, function() set(r, g, b, a) end)
            end
        end
        return orig(parent, opts)
    end
end

-- ------------------------------------------------------------
-- Text boxes that hold a value
-- ------------------------------------------------------------
local function WrapEdit(orig)
    return function(parent, opts)
        if not InWindow() or type(opts) ~= "table" or type(opts.onEnter) ~= "function"
            or type(opts.text) ~= "string" or not opts.text:find("%S") or opts.noUndo or opts._zUndo then
            return orig(parent, opts)
        end
        opts._zUndo = true
        local enter = opts.onEnter
        local key = {}
        local cur = opts.text
        local what = Name(opts.label, "a typed value")
        opts.onEnter = function(text, ...)
            local old = cur
            cur = text
            enter(text, ...)
            if type(text) == "string" and old ~= text then
                Push(key, what, function() cur = old enter(old) end, function() cur = text enter(text) end)
            end
        end
        return orig(parent, opts)
    end
end

if UI.Checkbox then UI.Checkbox = WrapTick(UI.Checkbox) end
if UI.Toggle then UI.Toggle = WrapTick(UI.Toggle) end
if UI.Slider then UI.Slider = WrapSlider(UI.Slider) end
if UI.Dropdown then UI.Dropdown = WrapDropdown(UI.Dropdown) end
if UI.ColorPicker then UI.ColorPicker = WrapColour(UI.ColorPicker) end
if UI.EditBox then UI.EditBox = WrapEdit(UI.EditBox) end
