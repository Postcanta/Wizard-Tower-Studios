--!strict
-- P10c: draws the battle tip GuideTips picks: a small panel beside the HUD region it is about, that region outlined,
-- and two buttons ("Got it", "Skip tips"). Owner: U. Lives inside the battle HUD's root (same coordinates, hidden
-- with it), drawn above the rest. It never takes taps meant for the HUD: only the panel itself is clickable, and the
-- outline lets everything through. Buttons are touch-sized (HudLayout.Rules.MinTouchTarget).

local GuiService = game:GetService("GuiService")

local GuideConfig = require("@game/ReplicatedStorage/Shared/Progression/GuideConfig")
local GuideTips = require("./GuideTips")
local HudLayout = require("./HudLayout")
local Palette = require("@game/ReplicatedStorage/Shared/Art/Palette")

export type Handlers = { onGotIt: () -> (), onSkip: () -> () }

export type GuideHud = {
	panel: Frame,
	title: TextLabel,
	text: TextLabel,
	gotIt: TextButton,
	skip: TextButton,
	outline: Frame,
	shownId: string?,
}

local GuideHud = {}

GuideHud.ZIndex = 50 -- above every HUD element

local function make(className: string, props: { [string]: any }): any
	local instance = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(instance :: any)[key] = value
		end
	end
	instance.Parent = props.Parent
	return instance
end

local function button(parent: Instance, text: string, primary: boolean, order: number): TextButton
	local b: TextButton = make("TextButton", {
		Parent = parent,
		Text = text,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = Palette.color(if primary then "Night" else "Parchment"),
		BackgroundColor3 = Palette.color(if primary then "Gold" else "Night"),
		BackgroundTransparency = if primary then 0 else 0.3,
		AutoButtonColor = true,
		Size = UDim2.new(0.5, -4, 0, HudLayout.Rules.MinTouchTarget),
		LayoutOrder = order,
		ZIndex = GuideHud.ZIndex + 1,
	})
	make("UICorner", { Parent = b, CornerRadius = UDim.new(0, 8) })
	return b
end

function GuideHud.new(root: GuiObject, handlers: Handlers): GuideHud
	local outline: Frame = make("Frame", {
		Parent = root,
		Name = "GuideOutline",
		BackgroundTransparency = 1,
		Active = false,
		Visible = false,
		ZIndex = GuideHud.ZIndex,
	})
	make("UIStroke", { Parent = outline, Color = Palette.color("Gold"), Thickness = 3 })
	make("UICorner", { Parent = outline, CornerRadius = UDim.new(0, 10) })

	local panel: Frame = make("Frame", {
		Parent = root,
		Name = "GuideTip",
		BackgroundColor3 = Palette.color("Night"),
		BackgroundTransparency = 0.05,
		AutomaticSize = Enum.AutomaticSize.Y,
		Active = true, -- taps on the panel stay on the panel
		Visible = false,
		ZIndex = GuideHud.ZIndex,
	})
	make("UICorner", { Parent = panel, CornerRadius = UDim.new(0, 10) })
	make("UIStroke", { Parent = panel, Color = Palette.color("Gold"), Thickness = 2 })
	make("UIPadding", {
		Parent = panel,
		PaddingTop = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
	})
	make("UIListLayout", { Parent = panel, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
	local title: TextLabel = make("TextLabel", {
		Parent = panel,
		Name = "Title",
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 17,
		TextColor3 = Palette.color("Gold"),
		TextXAlignment = Enum.TextXAlignment.Left,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		TextWrapped = true,
		LayoutOrder = 1,
		ZIndex = GuideHud.ZIndex + 1,
	})
	local text: TextLabel = make("TextLabel", {
		Parent = panel,
		Name = "Text",
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 15,
		TextColor3 = Palette.color("Parchment"),
		TextXAlignment = Enum.TextXAlignment.Left,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		TextWrapped = true,
		LayoutOrder = 2,
		ZIndex = GuideHud.ZIndex + 1,
	})
	local buttons: Frame = make("Frame", {
		Parent = panel,
		Name = "Buttons",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, HudLayout.Rules.MinTouchTarget),
		LayoutOrder = 3,
		ZIndex = GuideHud.ZIndex,
	})
	make("UIListLayout", {
		Parent = buttons,
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	local gotIt = button(buttons, "Got it", true, 1)
	local skip = button(buttons, "Skip tips", false, 2)
	gotIt.Name, skip.Name = "GotIt", "SkipTips"
	gotIt.Activated:Connect(handlers.onGotIt)
	skip.Activated:Connect(handlers.onSkip)
	return {
		panel = panel,
		title = title,
		text = text,
		gotIt = gotIt,
		skip = skip,
		outline = outline,
		shownId = nil,
	}
end

-- Shows `tip` (nil: hides it) placed for this layout; `screen` is the HUD root's size, `myRow` the player's party row.
function GuideHud.render(g: GuideHud, tip: GuideConfig.Tip?, layout: HudLayout.Layout?, screen: Vector2, myRow: number?)
	if not tip or not layout then
		g.panel.Visible = false
		g.outline.Visible = false
		g.shownId = nil
		return
	end
	local p = GuideTips.place(layout, tip.anchor, screen.X, screen.Y, myRow)
	if g.shownId ~= tip.id then
		g.shownId = tip.id
		g.title.Text = tip.title
		g.text.Text = tip.text
		-- A new tip: move a gamepad's selection to it so "Got it" is one press away.
		if GuiService.SelectedObject ~= nil then
			GuiService.SelectedObject = g.gotIt
		end
	end
	g.panel.AnchorPoint = Vector2.new(p.anchorX, p.anchorY)
	g.panel.Position = UDim2.fromOffset(p.x, p.y)
	g.panel.Size = UDim2.fromOffset(p.width, 0)
	g.panel.Visible = true
	local h = p.highlight
	g.outline.Position = UDim2.fromOffset(h.x - 3, h.y - 3)
	g.outline.Size = UDim2.fromOffset(h.w + 6, h.h + 6)
	g.outline.Visible = true
end

function GuideHud.destroy(g: GuideHud)
	g.panel:Destroy()
	g.outline:Destroy()
end

return table.freeze(GuideHud)
