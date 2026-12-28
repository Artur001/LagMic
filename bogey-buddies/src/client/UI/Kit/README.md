# UI kit

```luau
local Kit = require(script.Parent.Parent.UI.Kit)
local make = Kit.make
```

Sizes are **units**: a phone is about 390 units high, `Kit.screen` scales them to every device. Never use `TextScaled` (only
names that must be read to the end in a place that cannot grow may shrink), give texts room to grow (players can choose larger text), and keep things to tap at least 44 units large.
Constructors with a `props` table pass it on to the instance: position, size, `Parent`, `LayoutOrder` …
Parts that hold a value return a table: `gui` is the instance, the functions change it.

**Screens.** Keeps clear of the notch and of Roblox's top bar. Orders: HUD 10, podium 18, score card 20, menu 40, toasts 70, dialogs 80.
```luau
local screen = Kit.screen("Shop", 40) -- put things into screen.root; screen.gui.Enabled switches it
if Kit.display.isCompact() then ... end -- a phone; Kit.display.size in units, Kit.display.changed fires when it changes
```
**Instances.** `make` fills in good defaults; a function connects to the event of that name.
```luau
make("Frame", { Size = UDim2.fromOffset(100, 40), Parent = screen.root }, { make("UIListLayout"), child })
Kit.text("title", "Hole 3", { TextSize = Kit.theme.title }) -- "title", "body", "strong", "clock"
```
**Colours.** `Kit.theme`: `paper`, `shade`, `ink`, `muted`, `good`, `bad`, `info`, `gold` …; the accent belongs to the course.
```luau
Kit.follow(frame, function(accent) frame.BackgroundColor3 = accent.base end) -- now and when the course changes
label.TextColor3 = Kit.theme.on(frame.BackgroundColor3) -- ink or white
```
**Buttons.** If `onClick` waits (a request), the button shows a spinner and ignores clicks until it is done.
```luau
local join = Kit.button({ text = "Join", icon = "play", kind = "main", onClick = function() State.request("JoinFriend", id) end })
join.setEnabled(false); join.setText("Full") -- kinds: main, plain, good, bad; sizes: large, normal, small; round = true for one icon
```
A button for something that cannot be undone gets `hold = 0.5`: `onClick` comes when it was held that long and colour has filled it. `onTap`
is called for somebody who let go earlier. `press()` and `release()` belong to a key that does the same.

**Panel.** Stitched paper; with `title` a felt patch, with `onClose` a close button. Contents go into `body`.
```luau
local panel = Kit.panel({ title = "Friends", icon = "friends", onClose = close, props = { Size = UDim2.fromOffset(500, 300) } })
Kit.card({ Size = UDim2.new(1, 0, 0, 60), Parent = panel.body }) -- a flat area on paper that groups things
```
**Small parts.**
```luau
Kit.chip({ text = "Party", icon = "party", colour = Kit.theme.bad }) -- setText, setIcon, setColour
Kit.badge("3", { Parent = button.gui, Position = UDim2.new(1, -14, 0, -6) })
Kit.double(16, { Parent = disc }) -- "x2" in gold: counts double
Kit.icon("trophy", { size = 28, colour = Kit.theme.ink }, { Parent = row }) -- names: Shapes.luau; set, colour; plain = true: no gold
Kit.avatar({ userId = 123, name = "Ana", colour = Colours.of(2) }, 40, { Parent = row }) -- set(who); userId 0 is a bot
Kit.price(250, { Parent = row }) -- set(amount)
Kit.progress({ value = 0.4, props = { Parent = row } }) -- set(value, instant?)
Kit.spinner(32, Kit.theme.ink, { Parent = panel.body }) -- destroy it when the data has arrived
Kit.line("info", "One line of help with a picture.", { Parent = panel.body })
Kit.stitch(frame, Kit.theme.thread) -- a seam for your own surfaces
```
**Controls.** Setting them from code reports nothing.
```luau
Kit.toggle({ on = true, onChange = function(on) Settings.set("invert", on) end }) -- set(on)
Kit.slider({ value = 0.5, min = 0, max = 1, step = 0.1, write = nil, onChange = function(value) end }) -- set(value); full width
Kit.tabs({ tabs = { { id = "balls", text = "Balls", icon = "ball" } }, selected = "balls", onChange = show }) -- select(id)
```
**Lists.** Rows are created only as far as they can be seen and are used again, so `fill` must set everything.
```luau
local list = Kit.list({ rowHeight = 52, columns = 2, create = newRow, fill = function(row, item, index) row.name.Text = item.name end })
list.gui.Parent = panel.body; list.set(items) -- refresh(), reveal(index)
```
**Windows.** `focus.enter` makes a window work with a gamepad: selects a button, B calls the function. Call the result on closing.
```luau
local leave = Kit.focus.enter(panel.gui, close, firstButton)
Kit.dialog({ title = "Leave?", text = "Your round ends.", choices = { { text = "Leave", kind = "bad", onClick = go }, { text = "Stay" } } })
Kit.tooltip(button.gui, "Free look") -- mouse and gamepad only
Kit.hint(button.gui, Enum.KeyCode.ButtonY, "F") -- small sign: which button or key does the same; none on touch
```
**Motion.** Respects "less motion": then things are in their final place at once and only fade.
```luau
Kit.tween(frame, 0.2, { BackgroundTransparency = 0 }); Kit.spring(frame, { Position = place }) -- the second one overshoots a little
Kit.pop(label); Kit.appear(panel.gui); Kit.count(label, 0, 120, 0.8); Kit.fade(group, 0.35, 0.15); Kit.calm() -- calm: less motion wanted
```
**Sounds.** Buttons click by themselves. `Kit.sound("ui_open")` for the rest.

## Room on the screen

```lua
panel.Position = UDim2.new(0.5, 0, 0, Kit.display.top) -- the first free line below the strip with the strokes
Kit.display.changed:connect(arrange) -- size, factor or top changed: another window, a turned phone, larger letters
```

`UI/CoursePicture.luau` draws a course: `CoursePicture(Content.course("clover"), { Size = UDim2.fromOffset(150, 90), Parent = card })`.
