--[[
	Theme: shared look for all Gunplay UI (1910-40s field-kit style) and small UI builders.
]]

local Theme = {}

Theme.Colors = {
	Panel = Color3.fromRGB(26, 28, 22),
	PanelLight = Color3.fromRGB(44, 46, 37),
	Row = Color3.fromRGB(36, 38, 30),
	RowHover = Color3.fromRGB(56, 58, 46),
	Text = Color3.fromRGB(232, 224, 200),
	TextDim = Color3.fromRGB(160, 154, 134),
	Accent = Color3.fromRGB(198, 160, 82), -- brass
	AccentDark = Color3.fromRGB(120, 96, 48),
	Good = Color3.fromRGB(122, 160, 92),
	Bad = Color3.fromRGB(176, 66, 54),
	Locked = Color3.fromRGB(96, 44, 40),
}

Theme.Head = Enum.Font.Oswald
Theme.Body = Enum.Font.SourceSans
Theme.BodyBold = Enum.Font.SourceSansBold

function Theme.make(className: string, props, children)
	local inst = Instance.new(className)
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then
			(inst :: any)[k] = v
		end
	end
	for _, c in ipairs(children or {}) do
		c.Parent = inst
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function Theme.frame(props)
	props.BorderSizePixel = 0
	if props.BackgroundColor3 == nil then
		props.BackgroundColor3 = Theme.Colors.Panel
	end
	return Theme.make("Frame", props)
end

function Theme.label(props)
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.BorderSizePixel = 0
	props.Font = props.Font or Theme.Body
	props.TextColor3 = props.TextColor3 or Theme.Colors.Text
	props.TextSize = props.TextSize or 18
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	return Theme.make("TextLabel", props)
end

function Theme.button(props)
	props.BorderSizePixel = 0
	props.AutoButtonColor = false
	props.Font = props.Font or Theme.Head
	props.TextColor3 = props.TextColor3 or Theme.Colors.Text
	props.TextSize = props.TextSize or 18
	props.BackgroundColor3 = props.BackgroundColor3 or Theme.Colors.Row
	local b = Theme.make("TextButton", props)
	return b
end

function Theme.corner(parent, px)
	return Theme.make("UICorner", { CornerRadius = UDim.new(0, px or 3), Parent = parent })
end

function Theme.pad(parent, px)
	return Theme.make("UIPadding", {
		PaddingLeft = UDim.new(0, px), PaddingRight = UDim.new(0, px),
		PaddingTop = UDim.new(0, px), PaddingBottom = UDim.new(0, px), Parent = parent,
	})
end

function Theme.stroke(parent, color, thickness)
	return Theme.make("UIStroke", { Color = color or Theme.Colors.AccentDark, Thickness = thickness or 1, Parent = parent })
end

-- Heading with a brass rule underneath (Squad-like section header in our own style)
function Theme.header(parent, text, layoutOrder)
	local f = Theme.frame({ Name = "Header", Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, LayoutOrder = layoutOrder or 0, Parent = parent })
	Theme.label({ Text = string.upper(text), Font = Theme.Head, TextSize = 20, Size = UDim2.new(1, 0, 1, -3), Parent = f })
	Theme.frame({ Size = UDim2.new(1, 0, 0, 2), Position = UDim2.new(0, 0, 1, -2), BackgroundColor3 = Theme.Colors.Accent, Parent = f })
	return f
end

-- Role badge: an original stamped-insignia style tag with short code text
function Theme.badge(parent, code, color)
	local b = Theme.frame({ Name = "Badge", Size = UDim2.fromOffset(40, 24), BackgroundColor3 = color or Theme.Colors.AccentDark, Parent = parent })
	Theme.corner(b, 2)
	Theme.stroke(b, Theme.Colors.Accent, 1)
	Theme.label({ Text = code, Font = Theme.Head, TextSize = 14, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, Parent = b })
	return b
end

return Theme
