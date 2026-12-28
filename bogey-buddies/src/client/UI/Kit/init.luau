--!strict
--[[
	The building blocks of the interface. README.md shows every part with an example.
	Everything is measured in units; `Kit.screen` scales them to the device.
]]

local Avatar = require(script.Avatar)
local Button = require(script.Button)
local Choice = require(script.Choice)
local Dialog = require(script.Dialog)
local Focus = require(script.Focus)
local Hint = require(script.Hint)
local Icon = require(script.Icon)
local List = require(script.List)
local Motion = require(script.Motion)
local Screen = require(script.Screen)
local Sound = require(script.Sound)
local Spinner = require(script.Spinner)
local Surface = require(script.Surface)
local Text = require(script.Text)
local Theme = require(script.Theme)
local make = require(script.Make)

export type Props = make.Props
export type Accent = Theme.Accent
export type Avatar = Avatar.Avatar
export type Button = Button.Button
export type ButtonOptions = Button.Options
export type Chip = Surface.Chip
export type Icon = Icon.Icon
export type List = List.List
export type Panel = Surface.Panel
export type Price = Surface.Price
export type Progress = Surface.Progress
export type Screen = Screen.Screen
export type Slider = Choice.Slider
export type Tabs = Choice.Tabs
export type Toggle = Choice.Toggle
export type Who = Avatar.Who

return {
	theme = Theme,
	follow = Theme.follow,
	setAccent = Theme.setAccent,

	make = make,
	text = Text,
	icon = Icon.new,
	hasIcon = Icon.exists,

	screen = Screen.new,
	display = Screen, -- factor, size, changed, isCompact()

	button = Button,
	toggle = Choice.toggle,
	slider = Choice.slider,
	tabs = Choice.tabs,
	list = List,

	panel = Surface.panel,
	card = Surface.card,
	chip = Surface.chip,
	badge = Surface.badge,
	double = Surface.double,
	stitch = Surface.stitch,
	progress = Surface.progress,
	price = Surface.price,
	line = Dialog.line,
	avatar = Avatar,
	spinner = Spinner,

	dialog = Dialog.open,
	tooltip = Dialog.tooltip,
	focus = Focus,
	hint = Hint,

	calm = Motion.calm,
	tween = Motion.tween,
	spring = Motion.spring,
	pop = Motion.pop,
	appear = Motion.appear,
	count = Motion.count,
	fade = Motion.fade,
	run = Motion.run,
	regrow = Motion.regrow,
	stop = Motion.stop,

	sound = Sound,
}
