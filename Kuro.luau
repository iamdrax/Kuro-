local Kuro = {}
Kuro.__index = Kuro

Kuro.Version = "1.0"
Kuro.Flags = {}
Kuro.Windows = {}
Kuro.Connections = {}
Kuro.Instances = {}
Kuro.MemoryConfigs = {}

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local Stats = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer

local function New(className, props, children)
	local inst = Instance.new(className)
	pcall(function()
		inst.BorderSizePixel = 0
	end)
	if props then
		for key, value in pairs(props) do
			if key ~= "Parent" then
				inst[key] = value
			end
		end
	end
	if children then
		for _, child in ipairs(children) do
			child.Parent = inst
		end
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

local function Tween(object, duration, properties, style, direction)
	local tween = TweenService:Create(object, TweenInfo.new(duration or 0.18, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out), properties)
	tween:Play()
	return tween
end

local function Connect(signal, fn)
	local connection = signal:Connect(fn)
	table.insert(Kuro.Connections, connection)
	return connection
end

local function RandomString(length)
	local chars = "abcdefghijklmnopqrstuvwxyz"
	local result = ""
	for _ = 1, length or 10 do
		local index = math.random(1, #chars)
		result = result .. string.sub(chars, index, index)
	end
	return result
end

local function Round(value, increment)
	if not increment or increment <= 0 then
		return value
	end
	local snapped = math.floor(value / increment + 0.5) * increment
	local decimals = increment >= 1 and 0 or (increment >= 0.1 and 1 or 2)
	return tonumber(string.format("%." .. decimals .. "f", snapped))
end

local function FormatNumber(value, increment)
	local decimals = (increment and increment < 1) and (increment >= 0.1 and 1 or 2) or 0
	return string.format("%." .. decimals .. "f", value)
end

local Palette = {
	Window = Color3.fromRGB(24, 27, 33),
	Dock = Color3.fromRGB(28, 31, 38),
	Hero = Color3.fromRGB(38, 42, 50),
	Card = Color3.fromRGB(31, 34, 41),
	Row = Color3.fromRGB(44, 48, 56),
	Pill = Color3.fromRGB(28, 31, 38),
	Track = Color3.fromRGB(48, 52, 60),
	White = Color3.fromRGB(255, 255, 255),
	Text = Color3.fromRGB(255, 255, 255),
	SubText = Color3.fromRGB(185, 192, 204),
	Dim = Color3.fromRGB(128, 134, 146),
	Green = Color3.fromRGB(52, 199, 89),
	GreenLight = Color3.fromRGB(39, 201, 63),
	GreenText = Color3.fromRGB(140, 240, 170),
	Red = Color3.fromRGB(255, 95, 86),
	Yellow = Color3.fromRGB(255, 189, 46),
	SwitchOff = Color3.fromRGB(58, 62, 71),
	SwitchOffHero = Color3.fromRGB(72, 76, 86),
	SegmentIndicator = Color3.fromRGB(235, 236, 240),
	DarkText = Color3.fromRGB(24, 27, 33),
	Stroke = Color3.fromRGB(255, 255, 255),
	Black = Color3.fromRGB(0, 0, 0),
}

local ActiveDrag = nil

Connect(UserInputService.InputChanged, function(input)
	if ActiveDrag and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		if ActiveDrag.Move then
			ActiveDrag.Move(input.Position)
		end
	end
end)

Connect(UserInputService.InputEnded, function(input)
	if ActiveDrag and input.UserInputType == ActiveDrag.InputType then
		local drag = ActiveDrag
		ActiveDrag = nil
		if drag.Finish then
			drag.Finish()
		end
	end
end)

local function StartDrag(input, hitObject, onMove, onFinish)
	if ActiveDrag and ActiveDrag.Finish then
		ActiveDrag.Finish()
	end
	local disabled = {}
	if hitObject then
		local current = hitObject.Parent
		while current and current ~= game do
			if current:IsA("ScrollingFrame") then
				current.ScrollingEnabled = false
				table.insert(disabled, current)
			end
			current = current.Parent
		end
	end
	ActiveDrag = {
		InputType = input.UserInputType,
		Move = onMove,
		Finish = function()
			for _, frame in ipairs(disabled) do
				pcall(function()
					frame.ScrollingEnabled = true
				end)
			end
			if onFinish then
				onFinish()
			end
		end,
	}
	if onMove then
		onMove(input.Position)
	end
end

local FSOK = false
do
	local ok, result = pcall(function()
		return type(writefile) == "function"
			and type(readfile) == "function"
			and type(isfile) == "function"
			and type(isfolder) == "function"
			and type(makefolder) == "function"
			and type(listfiles) == "function"
	end)
	FSOK = ok and result == true
end

local function SerializeValue(value)
	local kind = typeof(value)
	if kind == "Color3" then
		return {
			__type = "Color3",
			R = math.floor(value.R * 255 + 0.5),
			G = math.floor(value.G * 255 + 0.5),
			B = math.floor(value.B * 255 + 0.5),
		}
	elseif kind == "EnumItem" then
		return {
			__type = "EnumItem",
			EnumType = value.EnumType == Enum.UserInputType and "UserInputType" or "KeyCode",
			Name = value.Name,
		}
	elseif kind == "table" then
		local isArray = true
		local count = 0
		for key in pairs(value) do
			if type(key) ~= "number" then
				isArray = false
			end
			count = count + 1
		end
		if isArray and count == #value then
			local array = {}
			for index, item in ipairs(value) do
				array[index] = SerializeValue(item)
			end
			return array
		end
		local dict = {}
		for key, item in pairs(value) do
			dict[tostring(key)] = SerializeValue(item)
		end
		return dict
	end
	return value
end

local function DeserializeValue(value)
	if typeof(value) == "table" then
		if value.__type then
			if value.__type == "Color3" then
				return Color3.fromRGB(value.R, value.G, value.B)
			elseif value.__type == "EnumItem" then
				if value.EnumType == "UserInputType" then
					return Enum.UserInputType[value.Name]
				end
				return Enum.KeyCode[value.Name]
			end
			return nil
		end
		local numbered = true
		local total = 0
		for key in pairs(value) do
			if type(key) == "number" then
				total = total + 1
			else
				numbered = false
			end
		end
		if numbered and total > 0 and total == #value then
			local array = {}
			for index = 1, total do
				array[index] = DeserializeValue(value[index])
			end
			return array
		end
		local dict = {}
		for key, item in pairs(value) do
			dict[key] = DeserializeValue(item)
		end
		return dict
	end
	return value
end

local function MakeFlag(window, options, value, setter)
	local flag = options and options.Flag
	if flag and flag ~= "" then
		local entry = { Value = value, Set = setter, Window = window }
		Kuro.Flags[flag] = entry
		return entry
	end
	return nil
end

local function CreateScreenGui()
	local gui = New("ScreenGui", {
		Name = RandomString(12),
		DisplayOrder = 999,
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local placed = false
	local okHidden, hidden = pcall(function()
		if gethui then
			return gethui()
		end
		return nil
	end)
	if okHidden and hidden then
		placed = pcall(function()
			gui.Parent = hidden
		end)
	end
	if not placed then
		local okCore, core = pcall(function()
			local target = game:GetService("CoreGui")
			if cloneref then
				target = cloneref(target)
			end
			return target
		end)
		if okCore and core then
			placed = pcall(function()
				gui.Parent = core
			end)
		end
	end
	if not placed then
		pcall(function()
			gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 5)
		end)
	end
	return gui
end

local RainbowSequence = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 82, 82)),
	ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 214, 82)),
	ColorSequenceKeypoint.new(0.33, Color3.fromRGB(116, 255, 116)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(82, 214, 255)),
	ColorSequenceKeypoint.new(0.67, Color3.fromRGB(126, 126, 255)),
	ColorSequenceKeypoint.new(0.83, Color3.fromRGB(255, 126, 214)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 82, 82)),
})

local function HoverFX(element)
	local base = element.BackgroundTransparency
	element.MouseEnter:Connect(function()
		Tween(element, 0.12, { BackgroundTransparency = math.max(0, base - 0.08) })
	end)
	element.MouseLeave:Connect(function()
		Tween(element, 0.12, { BackgroundTransparency = base })
	end)
end

local function CreateCaret(parent)
	local holder = New("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(10, 6),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = parent,
	})
	local square = New("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 6),
		Size = UDim2.fromOffset(7, 7),
		Rotation = 45,
		BackgroundColor3 = Palette.SubText,
		Parent = holder,
	})
	New("UICorner", { CornerRadius = UDim.new(0, 2), Parent = square })
	return holder
end

local function CreateSwitch(parent, default, offColor, onChange, compact)
	local width = compact and 42 or 46
	local height = compact and 24 or 26
	local thumbSize = compact and 18 or 22
	local onOffset = width - thumbSize - 2
	local switch = New("TextButton", {
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = offColor,
		BackgroundTransparency = 0.06,
		AutoButtonColor = false,
		Text = "",
		Parent = parent,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = switch })
	local thumb = New("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 2, 0.5, 0),
		Size = UDim2.fromOffset(thumbSize, thumbSize),
		BackgroundColor3 = Palette.White,
		Parent = switch,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = thumb })
	New("UIStroke", { Color = Palette.Black, Transparency = 0.55, Thickness = 2, Parent = thumb })
	local state = { Value = default and true or false }
	local api = {}
	local function Paint(animate)
		local targetColor = state.Value and Palette.Green or offColor
		local targetPosition = state.Value and UDim2.new(0, onOffset, 0.5, 0) or UDim2.new(0, 2, 0.5, 0)
		if animate then
			Tween(switch, 0.18, { BackgroundColor3 = targetColor })
			Tween(thumb, 0.18, { Position = targetPosition })
		else
			switch.BackgroundColor3 = targetColor
			thumb.Position = targetPosition
		end
	end
	function api.Set(value, animate)
		state.Value = value and true or false
		Paint(animate == true)
	end
	function api.Get()
		return state.Value
	end
	api.Frame = switch
	switch.MouseButton1Click:Connect(function()
		api.Set(not state.Value, true)
		if onChange then
			onChange(state.Value)
		end
	end)
	api.Set(state.Value, false)
	return api
end

local function CreateRow(container, options, reserve)
	options = options or {}
	local row = New("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Palette.Row,
		BackgroundTransparency = 0.28,
		Parent = container.Content,
	})
	New("UICorner", { CornerRadius = UDim.new(0, 10), Parent = row })
	New("UIPadding", {
		PaddingTop = UDim.new(0, 9),
		PaddingBottom = UDim.new(0, 9),
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
		Parent = row,
	})
	New("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
	local header = New("Frame", {
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = row,
	})
	local parts = { Row = row, Header = header }
	parts.Name = New("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -(reserve or 90), 1, 0),
		Font = Enum.Font.GothamMedium,
		Text = options.Name or "",
		TextSize = 13,
		TextColor3 = Palette.White,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = header,
	})
	if options.Description and options.Description ~= "" then
		parts.Desc = New("TextLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Font = Enum.Font.Gotham,
			Text = options.Description,
			TextSize = 11,
			TextColor3 = Palette.Dim,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = row,
		})
	end
	local right = New("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Parent = header,
	})
	New("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = right,
	})
	parts.Right = right
	return parts
end

local function RegisterObject(container, obj, row, options)
	options = options or {}
	obj.Row = row
	obj.SearchText = (options.Name or "") .. " " .. (options.Description or "")
	obj.Container = container
	table.insert(container.Objects, obj)
	return obj
end

local function CreatePopup(window, width)
	local overlay = New("TextButton", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Visible = false,
		ZIndex = 98,
		Parent = window.Gui,
	})
	local popup = New("CanvasGroup", {
		BackgroundColor3 = Palette.Dock,
		BackgroundTransparency = 0.05,
		Size = UDim2.fromOffset(width, 100),
		Visible = false,
		GroupTransparency = 1,
		ZIndex = 99,
		Parent = window.Gui,
	})
	New("UICorner", { CornerRadius = UDim.new(0, 12), Parent = popup })
	New("UIStroke", { Color = Palette.Stroke, Transparency = 0.88, Parent = popup })
	local list = New("Frame", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Parent = popup,
	})
	New("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
	New("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 6),
		PaddingRight = UDim.new(0, 6),
		Parent = list,
	})
	local api = { Popup = popup, Overlay = overlay, List = list, Width = width }
	function api.Close()
		overlay.Visible = false
		popup.Visible = false
	end
	function api.Open(x, y, height)
		local viewport = window.Gui.AbsoluteSize
		if y + height > viewport.Y - 8 then
			y = math.max(8, y - height - 40)
		end
		if x + width > viewport.X - 8 then
			x = math.max(8, viewport.X - width - 8)
		end
		popup.Size = UDim2.fromOffset(width, height)
		popup.Position = UDim2.fromOffset(x, y)
		popup.Visible = true
		overlay.Visible = true
		popup.GroupTransparency = 1
		Tween(popup, 0.16, { GroupTransparency = 0 })
	end
	overlay.MouseButton1Click:Connect(function()
		api.Close()
	end)
	return api
end

local function CreateFab(window, label, positionScale, onTap)
	local fab = New("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, positionScale or 0.5, 0),
		Size = UDim2.fromOffset(42, 42),
		BackgroundColor3 = Palette.Dock,
		BackgroundTransparency = 0.08,
		AutoButtonColor = false,
		Text = label,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = Palette.White,
		ZIndex = 20,
		Parent = window.Gui,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = fab })
	New("UIStroke", { Color = Palette.Stroke, Transparency = 0.84, Parent = fab })
	local dragOrigin = nil
	local moved = false
	fab.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragOrigin = input.Position
			moved = false
			StartDrag(input, fab, function(position)
				if (position - dragOrigin).Magnitude > 7 then
					moved = true
				end
				local viewport = window.Gui.AbsoluteSize
				local y = math.clamp(position.Y, 30, viewport.Y - 30)
				fab.Position = UDim2.new(1, -14, 0, y)
			end, function()
				dragOrigin = nil
				if not moved then
					onTap()
				end
			end)
		end
	end)
	return fab
end

local function CaptureInput(callback)
	local connection
	connection = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.Keyboard then
			if input.KeyCode == Enum.KeyCode.Escape then
				connection:Disconnect()
				callback(nil)
				return
			end
			connection:Disconnect()
			callback(input.KeyCode)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2 then
			connection:Disconnect()
			callback(input.UserInputType)
		end
	end)
	task.delay(8, function()
		if connection.Connected then
			connection:Disconnect()
			callback(nil)
		end
	end)
end

local function InputName(input)
	if typeof(input) == "EnumItem" then
		if input.EnumType == Enum.UserInputType then
			return string.gsub(input.Name, "MouseButton", "Mouse")
		end
		return input.Name
	end
	return "..."
end

local function BuildToggle(container, options)
	options = options or {}
	local parts = CreateRow(container, options, 62)
	local obj = {}
	local entry
	local switchApi
	local function Set(value, silent)
		value = value and true or false
		obj.Value = value
		if switchApi then
			switchApi.Set(value, true)
		end
		if entry then
			entry.Value = value
		end
		if not silent and options.Callback then
			options.Callback(value)
		end
	end
	switchApi = CreateSwitch(parts.Right, options.Default, Palette.SwitchOff, function(value)
		Set(value)
	end, true)
	entry = MakeFlag(container.Window, options, switchApi.Get(), Set)
	Set(switchApi.Get(), true)
	obj.Set = Set
	obj.Get = function()
		return obj.Value
	end
	return RegisterObject(container, obj, parts.Row, options)
end

local function BuildSlider(container, options)
	options = options or {}
	local min = tonumber(options.Min) or 0
	local max = tonumber(options.Max) or 100
	if max <= min then
		max = min + 1
	end
	local increment = tonumber(options.Increment) or 1
	if increment <= 0 then
		increment = 1
	end
	local suffix = options.Suffix or ""
	local showStepper = options.ShowStepper ~= false
	local value = math.clamp(tonumber(options.Default) or min, min, max)
	local parts = CreateRow(container, options, showStepper and 160 or 120)
	local obj = {}
	local entry
	local SetValue

	local readout = New("TextBox", {
		Size = UDim2.fromOffset(86, 24),
		BackgroundColor3 = Palette.Pill,
		BackgroundTransparency = 0.2,
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = Palette.White,
		Text = "",
		ClearTextOnFocus = false,
		LayoutOrder = 2,
		Parent = parts.Right,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = readout })
	New("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), Parent = readout })

	if showStepper then
		local function StepButton(text, delta, order)
			local button = New("TextButton", {
				Size = UDim2.fromOffset(24, 24),
				BackgroundColor3 = Palette.Pill,
				BackgroundTransparency = 0.2,
				AutoButtonColor = false,
				Text = text,
				Font = Enum.Font.GothamBold,
				TextSize = 14,
				TextColor3 = Palette.SubText,
				LayoutOrder = order,
				Parent = parts.Right,
			})
			New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = button })
			HoverFX(button)
			button.MouseButton1Click:Connect(function()
				SetValue(value + delta)
			end)
		end
		StepButton("-", -increment, 1)
		StepButton("+", increment, 3)
	end

	local trackHit = New("Frame", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		LayoutOrder = 10,
		Parent = parts.Row,
	})
	local track = New("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 0, 8),
		BackgroundColor3 = Palette.Track,
		Parent = trackHit,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = track })
	local fill = New("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = Palette.White,
		Parent = track,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = fill })
	local thumb = New("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(18, 18),
		BackgroundColor3 = Palette.White,
		ZIndex = 2,
		Parent = trackHit,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = thumb })
	New("UIStroke", { Color = Palette.Black, Transparency = 0.6, Thickness = 2, Parent = thumb })

	function SetValue(newValue, silent)
		newValue = math.clamp(Round(tonumber(newValue) or value, increment), min, max)
		value = newValue
		local alpha = (value - min) / (max - min)
		thumb.Position = UDim2.new(alpha, 0, 0.5, 0)
		fill.Size = UDim2.new(alpha, 0, 1, 0)
		if not readout:IsFocused() then
			readout.Text = FormatNumber(value, increment) .. suffix
		end
		obj.Value = value
		if entry then
			entry.Value = value
		end
		if not silent and options.Callback then
			options.Callback(value)
		end
	end

	entry = MakeFlag(container.Window, options, value, SetValue)
	SetValue(value, true)

	trackHit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			StartDrag(input, trackHit, function(position)
				local rel = math.clamp((position.X - trackHit.AbsolutePosition.X) / math.max(trackHit.AbsoluteSize.X, 1), 0, 1)
				SetValue(min + (max - min) * rel)
			end)
		end
	end)
	readout.FocusLost:Connect(function()
		local number = tonumber(string.match(readout.Text, "%-?%d+%.?%d*"))
		if number then
			SetValue(number)
		else
			readout.Text = FormatNumber(value, increment) .. suffix
		end
	end)
	obj.Set = SetValue
	obj.Get = function()
		return value
	end
	return RegisterObject(container, obj, parts.Row, options)
end

local function BuildRangeSlider(container, options)
	options = options or {}
	local min = tonumber(options.Min) or 0
	local max = tonumber(options.Max) or 100
	if max <= min then
		max = min + 1
	end
	local increment = tonumber(options.Increment) or 1
	if increment <= 0 then
		increment = 1
	end
	local suffix = options.Suffix or ""
	local low = math.clamp(tonumber(options.DefaultMin) or min, min, max)
	local high = math.clamp(tonumber(options.DefaultMax) or max, low, max)
	local parts = CreateRow(container, options, 150)
	local obj = {}
	local entry

	local readout = New("TextLabel", {
		Size = UDim2.fromOffset(118, 24),
		BackgroundColor3 = Palette.Pill,
		BackgroundTransparency = 0.2,
		Font = Enum.Font.GothamMedium,
		TextSize = 10,
		TextColor3 = Palette.White,
		Text = "",
		LayoutOrder = 1,
		Parent = parts.Right,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = readout })

	local trackHit = New("Frame", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		LayoutOrder = 10,
		Parent = parts.Row,
	})
	local track = New("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 0, 8),
		BackgroundColor3 = Palette.Track,
		Parent = trackHit,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = track })
	local fill = New("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = Palette.White,
		Parent = track,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = fill })
	local function RangeThumb()
		local thumbFrame = New("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(18, 18),
			BackgroundColor3 = Palette.White,
			ZIndex = 2,
			Parent = trackHit,
		})
		New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = thumbFrame })
		New("UIStroke", { Color = Palette.Black, Transparency = 0.6, Thickness = 2, Parent = thumbFrame })
		return thumbFrame
	end
	local thumbLow = RangeThumb()
	local thumbHigh = RangeThumb()

	local function Apply(silent)
		low = math.clamp(Round(low, increment), min, high)
		high = math.clamp(Round(high, increment), low, max)
		local span = max - min
		local alphaLow = (low - min) / span
		local alphaHigh = (high - min) / span
		thumbLow.Position = UDim2.new(alphaLow, 0, 0.5, 0)
		thumbHigh.Position = UDim2.new(alphaHigh, 0, 0.5, 0)
		fill.Position = UDim2.new(alphaLow, 0, 0, 0)
		fill.Size = UDim2.new(alphaHigh - alphaLow, 0, 1, 0)
		readout.Text = string.format("[%s%s - %s%s]", FormatNumber(low, increment), suffix, FormatNumber(high, increment), suffix)
		obj.Value = { Min = low, Max = high }
		if entry then
			entry.Value = obj.Value
		end
		if not silent and options.Callback then
			options.Callback({ Min = low, Max = high })
		end
	end

	local function Set(rangeValue, silent)
		if type(rangeValue) == "table" then
			low = tonumber(rangeValue.Min) or low
			high = tonumber(rangeValue.Max) or high
			Apply(silent)
		end
	end

	entry = MakeFlag(container.Window, options, { Min = low, Max = high }, Set)
	Apply(true)

	trackHit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local span = max - min
			local alphaLow = (low - min) / span
			local alphaHigh = (high - min) / span
			local relStart = math.clamp((input.Position.X - trackHit.AbsolutePosition.X) / math.max(trackHit.AbsoluteSize.X, 1), 0, 1)
			local useLow = math.abs(relStart - alphaLow) <= math.abs(relStart - alphaHigh)
			StartDrag(input, trackHit, function(position)
				local rel = math.clamp((position.X - trackHit.AbsolutePosition.X) / math.max(trackHit.AbsoluteSize.X, 1), 0, 1)
				if useLow then
					low = min + span * rel
				else
					high = min + span * rel
				end
				Apply()
			end)
		end
	end)
	obj.Set = Set
	obj.Get = function()
		return { Min = low, Max = high }
	end
	return RegisterObject(container, obj, parts.Row, options)
end

local function BuildSegmented(container, options)
	options = options or {}
	local items = {}
	for _, item in ipairs(options.Options or {}) do
		table.insert(items, tostring(item))
	end
	local count = math.max(#items, 1)
	local parts = CreateRow(container, options, 40)
	local holder = New("Frame", {
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundColor3 = Palette.Pill,
		BackgroundTransparency = 0.2,
		LayoutOrder = 10,
		Parent = parts.Row,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = holder })
	local indicator = New("Frame", {
		Size = UDim2.new(1 / count, -6, 1, -6),
		Position = UDim2.new(0, 3, 0, 3),
		BackgroundColor3 = Palette.SegmentIndicator,
		BackgroundTransparency = 0.08,
		Parent = holder,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = indicator })
	local buttons = {}
	local obj = {}
	local entry

	local function Select(index, silent)
		index = math.clamp(index, 1, #items)
		obj.Index = index
		obj.Value = items[index]
		Tween(indicator, 0.22, { Position = UDim2.new((index - 1) / count, 3, 0, 3) })
		for i, button in ipairs(buttons) do
			button.TextColor3 = i == index and Palette.DarkText or Palette.SubText
			button.Font = i == index and Enum.Font.GothamBold or Enum.Font.GothamMedium
		end
		if entry then
			entry.Value = obj.Value
		end
		if not silent and options.Callback then
			options.Callback(obj.Value)
		end
	end

	local function Set(value, silent)
		for i, item in ipairs(items) do
			if item == value then
				Select(i, silent)
				return
			end
		end
	end

	for i, item in ipairs(items) do
		local button = New("TextButton", {
			Size = UDim2.new(1 / count, 0, 1, 0),
			Position = UDim2.new((i - 1) / count, 0, 0, 0),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = item,
			Font = Enum.Font.GothamMedium,
			TextSize = 11,
			TextColor3 = Palette.SubText,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 2,
			Parent = holder,
		})
		button.MouseButton1Click:Connect(function()
			Select(i)
		end)
		table.insert(buttons, button)
	end

	local defaultIndex = 1
	if options.Default ~= nil then
		for i, item in ipairs(items) do
			if item == tostring(options.Default) then
				defaultIndex = i
			end
		end
	end
	entry = MakeFlag(container.Window, options, items[defaultIndex], Set)
	Select(defaultIndex, true)
	obj.Set = Set
	obj.Get = function()
		return obj.Value
	end
	return RegisterObject(container, obj, parts.Row, options)
end

local function BuildColorpicker(container, options)
	options = options or {}
	local defaultColor = typeof(options.Default) == "Color3" and options.Default or Color3.fromRGB(94, 148, 255)
	local parts = CreateRow(container, options, 50)
	local obj = {}
	local entry
	local color = defaultColor

	local swatch = New("TextButton", {
		Size = UDim2.fromOffset(26, 26),
		BackgroundColor3 = color,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = 1,
		Parent = parts.Right,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = swatch })
	local swatchRing = New("UIStroke", { Color = Palette.White, Transparency = 1, Thickness = 2, Parent = swatch })

	local expanded = New("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Visible = false,
		LayoutOrder = 10,
		Parent = parts.Row,
	})
	New("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = expanded })

	local hueHit = New("Frame", {
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = expanded,
	})
	local hueTrack = New("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, 0, 0, 12),
		Parent = hueHit,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = hueTrack })
	New("UIGradient", { Color = RainbowSequence, Parent = hueTrack })
	local hueCursor = New("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(18, 18),
		BackgroundColor3 = color,
		ZIndex = 2,
		Parent = hueHit,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = hueCursor })
	New("UIStroke", { Color = Palette.White, Transparency = 0.15, Thickness = 2, Parent = hueCursor })

	local hexBox = New("TextBox", {
		Size = UDim2.new(0, 104, 0, 26),
		BackgroundColor3 = Palette.Pill,
		BackgroundTransparency = 0.2,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = Palette.White,
		Text = "",
		ClearTextOnFocus = false,
		LayoutOrder = 2,
		Parent = expanded,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = hexBox })
	New("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = hexBox })

	local function HexText(value)
		return string.format("#%02X%02X%02X", math.floor(value.R * 255 + 0.5), math.floor(value.G * 255 + 0.5), math.floor(value.B * 255 + 0.5))
	end

	local function Set(newColor, silent)
		if typeof(newColor) ~= "Color3" then
			newColor = color
		end
		color = newColor
		local hue, saturation, brightness = Color3.toHSV(color)
		hueCursor.Position = UDim2.new(hue, 0, 0.5, 0)
		hueCursor.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
		swatch.BackgroundColor3 = color
		if not hexBox:IsFocused() then
			hexBox.Text = HexText(color)
		end
		obj.Value = color
		if entry then
			entry.Value = color
		end
		if not silent and options.Callback then
			options.Callback(color)
		end
	end

	if options.Presets and #options.Presets > 0 then
		local presetRow = New("Frame", {
			Size = UDim2.new(1, 0, 0, 22),
			BackgroundTransparency = 1,
			LayoutOrder = 3,
			Parent = expanded,
		})
		New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), Parent = presetRow })
		for _, preset in ipairs(options.Presets) do
			if typeof(preset) == "Color3" then
				local dot = New("TextButton", {
					Size = UDim2.fromOffset(20, 20),
					BackgroundColor3 = preset,
					AutoButtonColor = false,
					Text = "",
					Parent = presetRow,
				})
				New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = dot })
				dot.MouseButton1Click:Connect(function()
					Set(preset)
				end)
			end
		end
	end

	entry = MakeFlag(container.Window, options, color, Set)
	Set(color, true)

	swatch.MouseButton1Click:Connect(function()
		expanded.Visible = not expanded.Visible
		swatchRing.Transparency = expanded.Visible and 0.25 or 1
	end)
	hueHit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			StartDrag(input, hueHit, function(position)
				local rel = math.clamp((position.X - hueHit.AbsolutePosition.X) / math.max(hueHit.AbsoluteSize.X, 1), 0, 1)
				local _, saturation, brightness = Color3.toHSV(color)
				Set(Color3.fromHSV(rel, saturation, brightness))
			end)
		end
	end)
	hexBox.FocusLost:Connect(function()
		local text = string.gsub(hexBox.Text, "#", "")
		local r, g, b = string.match(string.lower(text), "^([0-9a-f][0-9a-f])([0-9a-f][0-9a-f])([0-9a-f][0-9a-f])$")
		if r then
			Set(Color3.fromRGB(tonumber("0x" .. r), tonumber("0x" .. g), tonumber("0x" .. b)))
		else
			hexBox.Text = HexText(color)
		end
	end)
	obj.Set = Set
	obj.Get = function()
		return color
	end
	return RegisterObject(container, obj, parts.Row, options)
end

local function BuildDropdown(container, options)
	options = options or {}
	local items = {}
	for _, item in ipairs(options.Options or {}) do
		table.insert(items, tostring(item))
	end
	local multi = options.Multi and true or false
	local parts = CreateRow(container, options, 170)
	local obj = {}
	local entry
	local selected = {}

	local valueButton = New("TextButton", {
		Size = UDim2.fromOffset(150, 26),
		BackgroundColor3 = Palette.Pill,
		BackgroundTransparency = 0.2,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = 1,
		Parent = parts.Right,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = valueButton })
	HoverFX(valueButton)
	New("TextLabel", {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(1, -34, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = Palette.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "None",
		Parent = valueButton,
	})
	CreateCaret(valueButton)

	local popupApi = CreatePopup(container.Window, 190)
	local listFrame = popupApi.List

	local searchBox = nil
	if options.Searchable then
		searchBox = New("TextBox", {
			Size = UDim2.new(1, 0, 0, 28),
			BackgroundColor3 = Palette.Pill,
			BackgroundTransparency = 0.2,
			Font = Enum.Font.Gotham,
			TextSize = 11,
			TextColor3 = Palette.White,
			PlaceholderText = "Search...",
			Text = "",
			ClearTextOnFocus = false,
			LayoutOrder = 1,
			Parent = listFrame,
		})
		New("UICorner", { CornerRadius = UDim.new(0, 8), Parent = searchBox })
		New("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = searchBox })
	end

	local scroll = New("ScrollingFrame", {
		Size = UDim2.new(1, 0, 1, searchBox and -32 or 0),
		BackgroundTransparency = 1,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = Palette.Dim,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		LayoutOrder = 2,
		Parent = listFrame,
	})
	New("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })

	local function GetValue()
		if multi then
			local out = {}
			for _, item in ipairs(items) do
				if selected[item] then
					table.insert(out, item)
				end
			end
			return out
		end
		return obj.Value
	end

	local function UpdateValueLabel()
		local label = valueButton:FindFirstChildOfClass("TextLabel")
		if multi then
			local count = 0
			for _ in pairs(selected) do
				count = count + 1
			end
			if count == 0 then
				label.Text = "None"
			elseif count == 1 then
				for key in pairs(selected) do
					label.Text = key
				end
			else
				label.Text = count .. " selected"
			end
		else
			label.Text = obj.Value or "None"
		end
	end

	local function Fire(silent)
		obj.Value = GetValue()
		if entry then
			entry.Value = obj.Value
		end
		UpdateValueLabel()
		if not silent and options.Callback then
			options.Callback(obj.Value)
		end
	end

	local function RebuildItems(filter)
		for _, child in ipairs(scroll:GetChildren()) do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
		local needle = filter and filter ~= "" and string.lower(filter) or nil
		for _, item in ipairs(items) do
			local visible = true
			if needle then
				visible = string.find(string.lower(item), needle, 1, true) ~= nil
			end
			if visible then
				local isSelected = multi and selected[item] == true or (not multi and obj.Value == item)
				local itemButton = New("TextButton", {
					Size = UDim2.new(1, 0, 0, 26),
					BackgroundColor3 = Palette.White,
					BackgroundTransparency = isSelected and 0.82 or 1,
					AutoButtonColor = false,
					Text = "",
					Parent = scroll,
				})
				New("UICorner", { CornerRadius = UDim.new(0, 8), Parent = itemButton })
				New("TextLabel", {
					Position = UDim2.fromOffset(10, 0),
					Size = UDim2.new(1, -40, 1, 0),
					BackgroundTransparency = 1,
					Font = Enum.Font.GothamMedium,
					TextSize = 11,
					TextColor3 = isSelected and Palette.White or Palette.SubText,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Text = item,
					Parent = itemButton,
				})
				local checkDot = New("Frame", {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -10, 0.5, 0),
					Size = UDim2.fromOffset(7, 7),
					BackgroundColor3 = Palette.White,
					BackgroundTransparency = isSelected and 0 or 1,
					Parent = itemButton,
				})
				New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = checkDot })
				New("UIStroke", { Color = Palette.White, Transparency = isSelected and 1 or 0.5, Parent = checkDot })
				itemButton.MouseButton1Click:Connect(function()
					if multi then
						if selected[item] then
							selected[item] = nil
						else
							selected[item] = true
						end
						RebuildItems(searchBox and searchBox.Text or nil)
						Fire()
					else
						obj.Value = item
						popupApi.Close()
						Fire()
						RebuildItems(nil)
					end
				end)
			end
		end
	end

	local function SetOptions(newOptions)
		items = {}
		for _, item in ipairs(newOptions or {}) do
			table.insert(items, tostring(item))
		end
		if multi then
			for key in pairs(selected) do
				local found = false
				for _, item in ipairs(items) do
					if item == key then
						found = true
					end
				end
				if not found then
					selected[key] = nil
				end
			end
		else
			local found = false
			for _, item in ipairs(items) do
				if item == obj.Value then
					found = true
				end
			end
			if not found then
				obj.Value = nil
			end
		end
		UpdateValueLabel()
	end

	local function Set(value, silent)
		if multi then
			selected = {}
			if type(value) == "table" then
				for _, entryValue in ipairs(value) do
					selected[tostring(entryValue)] = true
				end
			elseif value ~= nil then
				selected[tostring(value)] = true
			end
		else
			obj.Value = value ~= nil and tostring(value) or nil
		end
		Fire(silent)
		RebuildItems(nil)
	end

	if multi then
		if type(options.Default) == "table" then
			for _, defaultValue in ipairs(options.Default) do
				selected[tostring(defaultValue)] = true
			end
		elseif options.Default ~= nil then
			selected[tostring(options.Default)] = true
		end
	elseif options.Default ~= nil then
		obj.Value = tostring(options.Default)
	end

	entry = MakeFlag(container.Window, options, nil, Set)
	Fire(true)
	RebuildItems(nil)

	valueButton.MouseButton1Click:Connect(function()
		if popupApi.Popup.Visible then
			popupApi.Close()
			return
		end
		RebuildItems(nil)
		if searchBox then
			searchBox.Text = ""
		end
		local position = valueButton.AbsolutePosition
		local size = valueButton.AbsoluteSize
		local itemHeight = math.min(#items, 6) * 28 + 14
		local height = itemHeight + (searchBox and 34 or 0) + 10
		popupApi.Open(position.X + size.X - 190, position.Y + size.Y + 6, height)
		if searchBox then
			searchBox:ReleaseFocus()
		end
	end)

	if searchBox then
		searchBox:GetPropertyChangedSignal("Text"):Connect(function()
			RebuildItems(searchBox.Text)
		end)
	end

	obj.SetOptions = SetOptions
	obj.Set = Set
	obj.Get = function()
		return GetValue()
	end
	return RegisterObject(container, obj, parts.Row, options)
end

local function BuildKeybind(container, options)
	options = options or {}
	local mode = options.Mode == "Hold" and "Hold" or "Toggle"
	local bind = typeof(options.Default) == "EnumItem" and options.Default or Enum.KeyCode.Unknown
	local active = false
	local listening = false
	local parts = CreateRow(container, options, 170)
	local obj = {}
	local entry

	local modePill = New("TextLabel", {
		Size = UDim2.fromOffset(52, 24),
		BackgroundColor3 = Palette.Pill,
		BackgroundTransparency = 0.2,
		Font = Enum.Font.Gotham,
		TextSize = 10,
		TextColor3 = Palette.Dim,
		Text = mode,
		LayoutOrder = 1,
		Parent = parts.Right,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = modePill })

	local keyButton = New("TextButton", {
		Size = UDim2.fromOffset(84, 24),
		BackgroundColor3 = Palette.Pill,
		BackgroundTransparency = 0.2,
		AutoButtonColor = false,
		Text = InputName(bind),
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = Palette.White,
		LayoutOrder = 2,
		Parent = parts.Right,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = keyButton })
	HoverFX(keyButton)

	local function SetVisual(on)
		Tween(keyButton, 0.12, { BackgroundColor3 = on and Palette.Green or Palette.Pill })
	end

	local function Update()
		keyButton.Text = InputName(bind)
		modePill.Text = mode
	end

	local function Matches(input)
		if typeof(bind) ~= "EnumItem" then
			return false
		end
		if bind.EnumType == Enum.KeyCode then
			return input.KeyCode == bind
		end
		if bind.EnumType == Enum.UserInputType then
			return input.UserInputType == bind
		end
		return false
	end

	Connect(UserInputService.InputBegan, function(input, processed)
		if processed or listening or container.Window.Destroyed then
			return
		end
		if Matches(input) then
			if mode == "Toggle" then
				active = not active
				SetVisual(active)
				if options.Callback then
					options.Callback(active)
				end
			else
				active = true
				SetVisual(true)
				if options.Callback then
					options.Callback(true)
				end
			end
		end
	end)

	Connect(UserInputService.InputEnded, function(input)
		if listening or container.Window.Destroyed then
			return
		end
		if mode == "Hold" and active and Matches(input) then
			active = false
			SetVisual(false)
			if options.Callback then
				options.Callback(false)
			end
		end
	end)

	keyButton.MouseButton1Click:Connect(function()
		if listening then
			return
		end
		listening = true
		keyButton.Text = "..."
		CaptureInput(function(captured)
			listening = false
			if captured then
				bind = captured
				if entry then
					entry.Value = bind
				end
			end
			Update()
		end)
	end)

	keyButton.MouseButton2Click:Connect(function()
		mode = mode == "Toggle" and "Hold" or "Toggle"
		active = false
		SetVisual(false)
		Update()
	end)

	if options.MobileButton and UserInputService.TouchEnabled then
		local window = container.Window
		window.FabCount = window.FabCount + 1
		CreateFab(window, string.sub(options.Name or "K", 1, 1), 0.5 + (window.FabCount - 1) * 0.09, function()
			if mode == "Toggle" then
				active = not active
				SetVisual(active)
				if options.Callback then
					options.Callback(active)
				end
			else
				if options.Callback then
					options.Callback(true)
				end
				task.delay(0.35, function()
					if options.Callback then
						options.Callback(false)
					end
				end)
			end
		end)
	end

	local function Set(value, silent)
		if typeof(value) == "EnumItem" then
			bind = value
		end
		obj.Value = bind
		if entry then
			entry.Value = bind
		end
		Update()
	end

	entry = MakeFlag(container.Window, options, bind, Set)
	obj.Value = bind
	obj.Set = Set
	obj.Get = function()
		return bind
	end
	return RegisterObject(container, obj, parts.Row, options)
end

local function BuildInput(container, options)
	options = options or {}
	local parts = CreateRow(container, options, 10)
	local box = New("TextBox", {
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundColor3 = Palette.Pill,
		BackgroundTransparency = 0.2,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = Palette.White,
		PlaceholderText = options.Placeholder or "",
		Text = options.Default or "",
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 10,
		Parent = parts.Row,
	})
	New("UICorner", { CornerRadius = UDim.new(0, 8), Parent = box })
	New("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = box })
	local obj = {}
	local entry
	local function Set(value, silent)
		value = tostring(value or "")
		if box.Text ~= value then
			box.Text = value
		end
		obj.Value = value
		if entry then
			entry.Value = value
		end
		if not silent and options.Callback then
			options.Callback(value)
		end
	end
	box.FocusLost:Connect(function()
		Set(box.Text)
	end)
	entry = MakeFlag(container.Window, options, tostring(options.Default or ""), Set)
	obj.Set = Set
	obj.Get = function()
		return box.Text
	end
	return RegisterObject(container, obj, parts.Row, options)
end

local function BuildButton(container, options)
	options = options or {}
	local button = New("TextButton", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = Palette.Row,
		BackgroundTransparency = 0.15,
		AutoButtonColor = false,
		Text = options.Name or "Button",
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = Palette.White,
		Parent = container.Content,
	})
	New("UICorner", { CornerRadius = UDim.new(0, 10), Parent = button })
	HoverFX(button)
	button.MouseButton1Click:Connect(function()
		Tween(button, 0.1, { BackgroundTransparency = 0.35 })
		task.delay(0.12, function()
			Tween(button, 0.16, { BackgroundTransparency = 0.15 })
		end)
		if options.Callback then
			options.Callback()
		end
	end)
	local obj = {}
	return RegisterObject(container, obj, button, options)
end

local function BuildParagraph(container, options)
	options = options or {}
	local holder = New("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = container.Content,
	})
	New("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = holder })
	if options.Title and options.Title ~= "" then
		New("TextLabel", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 0, 16),
			Font = Enum.Font.GothamBold,
			Text = options.Title,
			TextSize = 13,
			TextColor3 = Palette.White,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 1,
			Parent = holder,
		})
	end
	New("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		Text = options.Text or "",
		TextSize = 12,
		TextColor3 = Palette.SubText,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 2,
		Parent = holder,
	})
	local obj = {}
	return RegisterObject(container, obj, holder, { Name = options.Title or "", Description = options.Text or "" })
end

local function AttachControls(container)
	function container:CreateToggle(options)
		return BuildToggle(container, options)
	end
	function container:CreateSlider(options)
		return BuildSlider(container, options)
	end
	function container:CreateRangeSlider(options)
		return BuildRangeSlider(container, options)
	end
	function container:CreateSegmented(options)
		return BuildSegmented(container, options)
	end
	function container:CreateColorpicker(options)
		return BuildColorpicker(container, options)
	end
	function container:CreateDropdown(options)
		return BuildDropdown(container, options)
	end
	function container:CreateKeybind(options)
		return BuildKeybind(container, options)
	end
	function container:CreateInput(options)
		return BuildInput(container, options)
	end
	function container:CreateButton(options)
		return BuildButton(container, options)
	end
	function container:CreateParagraph(options)
		return BuildParagraph(container, options)
	end
	return container
end

local function BuildHeroModule(tab, options)
	options = options or {}
	local card = New("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Palette.Hero,
		BackgroundTransparency = 0.35,
		Parent = tab.Page,
	})
	New("UICorner", { CornerRadius = UDim.new(0, 14), Parent = card })
	New("UIStroke", { Color = Palette.Stroke, Transparency = 0.88, Thickness = 1, Parent = card })
	New("UIPadding", {
		PaddingTop = UDim.new(0, 14),
		PaddingBottom = UDim.new(0, 14),
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
		Parent = card,
	})
	New("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = card })

	local header = New("Frame", {
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Parent = card,
	})
	local titleRow = New("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, -60, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = header,
	})
	New("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = titleRow,
	})
	New("TextLabel", {
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 0, 20),
		Font = Enum.Font.GothamBold,
		Text = options.Name or "Module",
		TextSize = 16,
		TextColor3 = Palette.White,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		LayoutOrder = 1,
		Parent = titleRow,
	})

	local bind = typeof(options.Keybind) == "EnumItem" and options.Keybind or nil
	local capturing = false

	local badge = New("TextButton", {
		BackgroundColor3 = Palette.Pill,
		BackgroundTransparency = 0.15,
		AutoButtonColor = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 0, 20),
		Font = Enum.Font.GothamMedium,
		TextSize = 10,
		TextColor3 = Palette.SubText,
		Text = "[Key]",
		LayoutOrder = 2,
		Parent = titleRow,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = badge })
	New("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = badge })

	local tagPill = nil
	if options.Tag and options.Tag ~= "" then
		tagPill = New("TextLabel", {
			BackgroundColor3 = Palette.White,
			BackgroundTransparency = 0.86,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 0, 20),
			Font = Enum.Font.GothamMedium,
			TextSize = 10,
			TextColor3 = Palette.SubText,
			Text = options.Tag,
			LayoutOrder = 3,
			Parent = titleRow,
		})
		New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = tagPill })
		New("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = tagPill })
	end

	local obj = {}
	local entry
	local switchApi
	local Set

	switchApi = CreateSwitch(header, options.Default, Palette.SwitchOffHero, function(value)
		Set(value)
	end)
	switchApi.Frame.AnchorPoint = Vector2.new(1, 0.5)
	switchApi.Frame.Position = UDim2.new(1, 0, 0.5, 0)

	if options.Description and options.Description ~= "" then
		New("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = Enum.Font.Gotham,
			Text = options.Description,
			TextSize = 12,
			TextColor3 = Palette.SubText,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 2,
			Parent = card,
		})
	end

	local body = New("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Parent = card,
	})
	New("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = body })

	local container = {
		Content = body,
		Tab = tab,
		Window = tab.Window,
		Objects = {},
		Frame = card,
		SearchText = (options.Name or "") .. " " .. (options.Description or ""),
	}
	AttachControls(container)
	table.insert(tab.Containers, container)

	function Set(value, silent)
		value = value and true or false
		obj.Value = value
		switchApi.Set(value, true)
		if tagPill then
			if value then
				tagPill.BackgroundColor3 = Palette.Green
				tagPill.BackgroundTransparency = 0.78
				tagPill.TextColor3 = Palette.GreenText
			else
				tagPill.BackgroundColor3 = Palette.White
				tagPill.BackgroundTransparency = 0.86
				tagPill.TextColor3 = Palette.SubText
			end
		end
		if entry then
			entry.Value = value
		end
		if not silent and options.Callback then
			options.Callback(value)
		end
	end

	local function RefreshBadge()
		badge.Text = bind and ("[" .. InputName(bind) .. "]") or "[Key]"
	end
	RefreshBadge()

	badge.MouseButton1Click:Connect(function()
		if capturing then
			return
		end
		capturing = true
		badge.Text = "[...]"
		CaptureInput(function(captured)
			capturing = false
			if captured then
				bind = captured
			end
			RefreshBadge()
		end)
	end)

	Connect(UserInputService.InputBegan, function(input, processed)
		if processed or capturing or not bind or tab.Window.Destroyed then
			return
		end
		local matched = (bind.EnumType == Enum.KeyCode and input.KeyCode == bind)
			or (bind.EnumType == Enum.UserInputType and input.UserInputType == bind)
		if matched then
			Set(not obj.Value)
		end
	end)

	if options.MobileButton and UserInputService.TouchEnabled then
		local window = tab.Window
		window.FabCount = window.FabCount + 1
		CreateFab(window, string.sub(options.Name or "K", 1, 1), 0.5 + (window.FabCount - 1) * 0.09, function()
			Set(not obj.Value)
		end)
	end

	entry = MakeFlag(tab.Window, options, options.Default and true or false, Set)
	Set(options.Default and true or false, true)
	container.Set = Set
	container.Get = function()
		return obj.Value
	end
	return container
end

local function BuildCard(tab, bentoRow, options)
	options = options or {}
	local parentFrame = bentoRow and bentoRow.Frame or tab.Page
	local card = New("Frame", {
		Size = bentoRow and UDim2.new(0.5, -5, 0, 0) or UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Palette.Card,
		BackgroundTransparency = 0.18,
		Parent = parentFrame,
	})
	New("UICorner", { CornerRadius = UDim.new(0, 14), Parent = card })
	New("UIStroke", { Color = Palette.Stroke, Transparency = 0.9, Parent = card })
	New("UIPadding", {
		PaddingTop = UDim.new(0, 12),
		PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
		Parent = card,
	})
	New("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = card })
	if options.Title and options.Title ~= "" then
		New("TextLabel", {
			Size = UDim2.new(1, 0, 0, 16),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			Text = options.Title,
			TextSize = 13,
			TextColor3 = Palette.White,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 1,
			Parent = card,
		})
	end
	local body = New("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = card,
	})
	New("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = body })
	local container = {
		Content = body,
		Tab = tab,
		Window = tab.Window,
		Objects = {},
		Frame = card,
		SearchText = options.Title or "",
	}
	AttachControls(container)
	table.insert(tab.Containers, container)
	if bentoRow then
		card.LayoutOrder = #bentoRow.Cards + 1
		table.insert(bentoRow.Cards, container)
	end
	return container
end

local function BuildBentoRow(tab)
	local row = New("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Parent = tab.Page,
	})
	New("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = row,
	})
	local api = { Frame = row, Cards = {} }
	function api:CreateCard(cardOptions)
		return BuildCard(tab, self, cardOptions)
	end
	table.insert(tab.BentoRows, api)
	return api
end

local DOCK_WIDTH = 145
local PANEL_WIDTH = 510
local PANEL_GAP = 12
local WINDOW_HEIGHT = 400
local EXPANDED_HEIGHT = 512
local WINDOW_WIDTH = DOCK_WIDTH + PANEL_GAP + PANEL_WIDTH

function Kuro:CreateWindow(config)
	config = config or {}

	local Window = {}
	Window.Name = config.Name or "KURO"
	Window.Subtitle = config.Subtitle or "v1.0"
	Window.ConfigFolder = config.ConfigFolder or "KuroConfigs"
	Window.ToggleKey = config.ToggleKey or Enum.KeyCode.RightShift
	Window.Tabs = {}
	Window.ActiveTab = nil
	Window.Minimized = false
	Window.Expanded = false
	Window.Destroyed = false
	Window.DragOffset = Vector2.new(0, 0)
	Window.FabCount = 0
	Window.Connections = {}

	local function WindowConnect(signal, fn)
		local connection = signal:Connect(fn)
		table.insert(Window.Connections, connection)
		table.insert(Kuro.Connections, connection)
		return connection
	end

	local gui = CreateScreenGui()
	table.insert(Kuro.Instances, gui)
	table.insert(Kuro.Windows, Window)
	Window.Gui = gui

	local root = New("Frame", {
		Name = RandomString(8),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Size = UDim2.fromOffset(WINDOW_WIDTH, WINDOW_HEIGHT),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Window.Root = root
	local uiScale = New("UIScale", { Scale = 1, Parent = root })

	local function UpdateScale()
		local viewport = gui.AbsoluteSize
		if viewport.X <= 0 or viewport.Y <= 0 then
			return
		end
		local scaleX = (viewport.X - 16) / WINDOW_WIDTH
		local scaleY = (viewport.Y - 16) / (EXPANDED_HEIGHT + 80)
		uiScale.Scale = math.max(0.4, math.min(1, scaleX, scaleY))
	end
	UpdateScale()
	WindowConnect(gui:GetPropertyChangedSignal("AbsoluteSize"), UpdateScale)

	local dock = New("Frame", {
		Size = UDim2.new(0, DOCK_WIDTH, 1, 0),
		BackgroundColor3 = Palette.Dock,
		BackgroundTransparency = 0.14,
		Parent = root,
	})
	New("UICorner", { CornerRadius = UDim.new(0, 18), Parent = dock })
	New("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.9),
			NumberSequenceKeypoint.new(0.5, 0.96),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = dock,
	})
	New("UIStroke", { Color = Palette.Stroke, Transparency = 0.86, Thickness = 1, Parent = dock })

	local traffic = New("Frame", {
		Size = UDim2.new(1, -32, 0, 12),
		Position = UDim2.fromOffset(16, 14),
		BackgroundTransparency = 1,
		Parent = dock,
	})
	New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), Parent = traffic })

	local function TrafficDot(color, glyph, onClick)
		local button = New("TextButton", {
			Size = UDim2.fromOffset(12, 12),
			BackgroundColor3 = color,
			AutoButtonColor = false,
			Text = "",
			Parent = traffic,
		})
		New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = button })
		local glyphLabel = New("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			Text = glyph,
			TextSize = 9,
			TextColor3 = Color3.fromRGB(46, 48, 54),
			TextTransparency = 1,
			Parent = button,
		})
		button.MouseEnter:Connect(function()
			glyphLabel.TextTransparency = 0.15
		end)
		button.MouseLeave:Connect(function()
			glyphLabel.TextTransparency = 1
		end)
		button.MouseButton1Click:Connect(onClick)
		return button
	end

	TrafficDot(Palette.Red, "x", function()
		Kuro:Destroy()
	end)
	TrafficDot(Palette.Yellow, "-", function()
		Window:Minimize()
	end)
	TrafficDot(Palette.GreenLight, "+", function()
		Window:ExpandToggle()
	end)

	local titleBlock = New("Frame", {
		Position = UDim2.fromOffset(16, 38),
		Size = UDim2.new(1, -32, 0, 42),
		BackgroundTransparency = 1,
		Parent = dock,
	})
	New("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 22),
		Font = Enum.Font.GothamBold,
		Text = Window.Name,
		TextSize = 20,
		TextColor3 = Palette.White,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = titleBlock,
	})
	New("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, 0, 0, 14),
		Font = Enum.Font.Gotham,
		Text = Window.Subtitle,
		TextSize = 11,
		TextColor3 = Palette.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = titleBlock,
	})

	local dockTabs = New("ScrollingFrame", {
		Position = UDim2.fromOffset(10, 94),
		Size = UDim2.new(1, -20, 1, -106),
		BackgroundTransparency = 1,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = Palette.Dim,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = dock,
	})
	New("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = dockTabs })
	New("UIPadding", { PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2), Parent = dockTabs })

	local panel = New("Frame", {
		Position = UDim2.fromOffset(DOCK_WIDTH + PANEL_GAP, 0),
		Size = UDim2.new(1, -(DOCK_WIDTH + PANEL_GAP), 1, 0),
		BackgroundColor3 = Palette.Window,
		BackgroundTransparency = 0.14,
		Parent = root,
	})
	New("UICorner", { CornerRadius = UDim.new(0, 18), Parent = panel })
	New("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.92),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = panel,
	})
	New("UIStroke", { Color = Palette.Stroke, Transparency = 0.86, Thickness = 1, Parent = panel })

	local header = New("Frame", {
		Size = UDim2.new(1, 0, 0, 56),
		BackgroundTransparency = 1,
		Parent = panel,
	})
	local headerTitle = New("TextLabel", {
		Position = UDim2.fromOffset(18, 0),
		Size = UDim2.new(1, -380, 1, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = string.upper(Window.Name),
		TextSize = 20,
		TextColor3 = Palette.White,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = header,
	})
	local pageSearch = New("TextBox", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -196, 0.5, 0),
		Size = UDim2.new(0.3, 0, 0, 30),
		BackgroundColor3 = Palette.Pill,
		BackgroundTransparency = 0.2,
		PlaceholderText = "Search...",
		Text = "",
		Font = Enum.Font.Gotham,
		TextSize = 12,
		TextColor3 = Palette.White,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = header,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = pageSearch })
	New("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = pageSearch })

	local headerCluster = New("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.new(0, 0, 0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Parent = header,
	})
	New("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = headerCluster,
	})

	local telemetry = New("TextLabel", {
		Size = UDim2.fromOffset(104, 26),
		BackgroundColor3 = Palette.Pill,
		BackgroundTransparency = 0.2,
		Font = Enum.Font.Gotham,
		TextSize = 10,
		TextColor3 = Palette.SubText,
		Text = "--ms | -- FPS",
		LayoutOrder = 1,
		Parent = headerCluster,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = telemetry })

	local moreButton = New("TextButton", {
		Size = UDim2.fromOffset(26, 26),
		BackgroundColor3 = Palette.Pill,
		BackgroundTransparency = 0.2,
		AutoButtonColor = false,
		Text = "...",
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = Palette.SubText,
		LayoutOrder = 2,
		Parent = headerCluster,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = moreButton })
	HoverFX(moreButton)

	local closeButton = New("TextButton", {
		Size = UDim2.fromOffset(26, 26),
		BackgroundColor3 = Palette.Pill,
		BackgroundTransparency = 0.2,
		AutoButtonColor = false,
		Text = "X",
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = Palette.SubText,
		LayoutOrder = 3,
		Parent = headerCluster,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = closeButton })
	HoverFX(closeButton)

	local pages = New("Frame", {
		Position = UDim2.fromOffset(0, 56),
		Size = UDim2.new(1, 0, 1, -56),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = panel,
	})

	local function ApplySearch(query)
		local tab = Window.ActiveTab
		if not tab then
			return
		end
		local needle = string.lower(query or "")
		local function Match(text)
			return needle == "" or string.find(string.lower(text or ""), needle, 1, true) ~= nil
		end
		for _, container in ipairs(tab.Containers) do
			local ownMatch = Match(container.SearchText)
			local anyVisible = false
			for _, item in ipairs(container.Objects) do
				local visible = ownMatch or Match(item.SearchText)
				item.Row.Visible = visible
				if visible then
					anyVisible = true
				end
			end
			if #container.Objects == 0 then
				anyVisible = true
			end
			container.Frame.Visible = anyVisible
		end
		for _, bentoRow in ipairs(tab.BentoRows) do
			local anyVisible = false
			for _, card in ipairs(bentoRow.Cards) do
				if card.Frame.Visible then
					anyVisible = true
				end
			end
			bentoRow.Frame.Visible = anyVisible
		end
		local anyContainer = false
		for _, container in ipairs(tab.Containers) do
			if container.Frame.Visible then
				anyContainer = true
			end
		end
		tab.EmptyLabel.Visible = not anyContainer
	end
	Window.ApplySearch = ApplySearch

	pageSearch:GetPropertyChangedSignal("Text"):Connect(function()
		ApplySearch(pageSearch.Text)
	end)

	local fpsFrames = 0
	local fpsClock = 0
	WindowConnect(RunService.RenderStepped, function(delta)
		if Window.Destroyed then
			return
		end
		fpsFrames = fpsFrames + 1
		fpsClock = fpsClock + delta
		if fpsClock >= 0.5 then
			local fps = math.floor(fpsFrames / fpsClock + 0.5)
			fpsFrames = 0
			fpsClock = 0
			local okPing, ping = pcall(function()
				return math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5)
			end)
			telemetry.Text = string.format("%dms | %d FPS", okPing and ping or 0, fps)
		end
	end)

	local floatPill = New("TextButton", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -18, 1, -18),
		Size = UDim2.new(0, 0, 0, 38),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Palette.Dock,
		BackgroundTransparency = 0.08,
		AutoButtonColor = false,
		Text = "",
		Visible = false,
		ZIndex = 20,
		Parent = gui,
	})
	New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = floatPill })
	New("UIStroke", { Color = Palette.Stroke, Transparency = 0.86, Parent = floatPill })
	do
		local floatRow = New("Frame", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundTransparency = 1,
			Parent = floatPill,
		})
		New("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
			Parent = floatRow,
		})
		New("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14), Parent = floatRow })
		local floatDot = New("Frame", {
			Size = UDim2.fromOffset(8, 8),
			BackgroundColor3 = Palette.GreenLight,
			Parent = floatRow,
		})
		New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = floatDot })
		New("TextLabel", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 0, 20),
			Font = Enum.Font.GothamBold,
			Text = Window.Name .. " " .. Window.Subtitle,
			TextSize = 12,
			TextColor3 = Palette.White,
			Parent = floatRow,
		})
	end
	floatPill.MouseButton1Click:Connect(function()
		Window:Restore()
	end)

	local morePopup = CreatePopup(Window, 170)
	local function AddMenuItem(text, callback)
		local item = New("TextButton", {
			Size = UDim2.new(1, 0, 0, 28),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = "",
			Parent = morePopup.List,
		})
		local itemLabel = New("TextLabel", {
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(1, -20, 1, 0),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamMedium,
			Text = text,
			TextSize = 12,
			TextColor3 = Palette.SubText,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = item,
		})
		item.MouseEnter:Connect(function()
			itemLabel.TextColor3 = Palette.White
		end)
		item.MouseLeave:Connect(function()
			itemLabel.TextColor3 = Palette.SubText
		end)
		item.MouseButton1Click:Connect(function()
			morePopup.Close()
			callback()
		end)
	end
	AddMenuItem("Reset Position", function()
		Window.DragOffset = Vector2.new(0, 0)
		root.Position = UDim2.new(0.5, 0, 0.5, 0)
	end)
	AddMenuItem("Minimize", function()
		Window:Minimize()
	end)
	AddMenuItem("Unload Kuro", function()
		Kuro:Destroy()
	end)

	moreButton.MouseButton1Click:Connect(function()
		if morePopup.Popup.Visible then
			morePopup.Close()
			return
		end
		local position = moreButton.AbsolutePosition
		local size = moreButton.AbsoluteSize
		morePopup.Open(position.X - 170 + size.X, position.Y + size.Y + 8, 3 * 28 + 16)
	end)

	closeButton.MouseButton1Click:Connect(function()
		Window:Minimize()
	end)

	function Window:Minimize()
		if Window.Minimized then
			return
		end
		Window.Minimized = true
		root.Visible = false
		floatPill.Visible = true
		floatPill.Position = UDim2.new(1, -18, 1, 46)
		Tween(floatPill, 0.32, { Position = UDim2.new(1, -18, 1, -18) })
	end

	function Window:Restore()
		if not Window.Minimized then
			return
		end
		Window.Minimized = false
		Tween(floatPill, 0.2, { Position = UDim2.new(1, -18, 1, 46) })
		task.delay(0.22, function()
			floatPill.Visible = false
		end)
		root.Visible = true
	end

	function Window:Toggle()
		if Window.Minimized then
			Window:Restore()
			return
		end
		root.Visible = not root.Visible
	end

	function Window:ExpandToggle()
		Window.Expanded = not Window.Expanded
		Tween(root, 0.32, { Size = UDim2.fromOffset(WINDOW_WIDTH, Window.Expanded and EXPANDED_HEIGHT or WINDOW_HEIGHT) })
	end

	WindowConnect(UserInputService.InputBegan, function(input, processed)
		if processed or Window.Destroyed or not root.Visible then
			return
		end
		if Window.ToggleKey ~= Enum.KeyCode.Unknown and input.KeyCode == Window.ToggleKey then
			Window:Toggle()
		end
	end)

	local function BeginWindowDrag(input)
		local last = nil
		StartDrag(input, root, function(position)
			if last then
				Window.DragOffset = Window.DragOffset + Vector2.new(position.X - last.X, position.Y - last.Y)
			end
			last = position
			root.Position = UDim2.new(0.5, Window.DragOffset.X, 0.5, Window.DragOffset.Y)
		end)
	end

	WindowConnect(UserInputService.InputBegan, function(input, processed)
		if processed or Window.Destroyed or not root.Visible then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local position = input.Position
		local dockPos = dock.AbsolutePosition
		local dockSize = dock.AbsoluteSize
		local headerPos = header.AbsolutePosition
		local headerSize = header.AbsoluteSize
		local overDock = position.X >= dockPos.X and position.X <= dockPos.X + dockSize.X and position.Y >= dockPos.Y and position.Y <= dockPos.Y + dockSize.Y
		local overHeader = position.X >= headerPos.X and position.X <= headerPos.X + headerSize.X and position.Y >= headerPos.Y and position.Y <= headerPos.Y + headerSize.Y
		if overDock or overHeader then
			BeginWindowDrag(input)
		end
	end)

	if UserInputService.TouchEnabled then
		CreateFab(Window, "K", 0.32, function()
			Window:Toggle()
		end)
	end

	function Window:Destroy()
		Window.Destroyed = true
		for _, connection in ipairs(Window.Connections) do
			pcall(function()
				connection:Disconnect()
			end)
		end
		gui:Destroy()
		for index = #Kuro.Windows, 1, -1 do
			if Kuro.Windows[index] == Window then
				table.remove(Kuro.Windows, index)
			end
		end
		for flag, entry in pairs(Kuro.Flags) do
			if entry.Window == Window then
				Kuro.Flags[flag] = nil
			end
		end
	end

	local tabOrder = 0
	function Window:CreateTab(tabConfig)
		tabConfig = tabConfig or {}
		tabOrder = tabOrder + 1
		local Tab = {
			Name = tabConfig.Name or "Tab",
			Icon = tabConfig.Icon,
			Window = Window,
			Objects = {},
			Containers = {},
			BentoRows = {},
			CurrentRow = nil,
		}

		local page = New("ScrollingFrame", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundTransparency = 1,
			ScrollBarThickness = 3,
			ScrollBarImageColor3 = Palette.Dim,
			ScrollBarImageTransparency = 0.3,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			Visible = false,
			Parent = pages,
		})
		New("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = page })
		New("UIPadding", {
			PaddingTop = UDim.new(0, 14),
			PaddingBottom = UDim.new(0, 14),
			PaddingLeft = UDim.new(0, 14),
			PaddingRight = UDim.new(0, 14),
			Parent = page,
		})
		Tab.Page = page

		Tab.EmptyLabel = New("TextLabel", {
			Size = UDim2.new(1, 0, 0, 36),
			BackgroundTransparency = 1,
			Font = Enum.Font.Gotham,
			Text = "No results",
			TextSize = 13,
			TextColor3 = Palette.Dim,
			Visible = false,
			Parent = page,
		})

		local button = New("TextButton", {
			Size = UDim2.new(1, 0, 0, 34),
			BackgroundColor3 = Palette.White,
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = "",
			LayoutOrder = tabOrder,
			Parent = dockTabs,
		})
		New("UICorner", { CornerRadius = UDim.new(0, 10), Parent = button })
		local pill = New("Frame", {
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundColor3 = Palette.White,
			BackgroundTransparency = 0.86,
			Visible = false,
			Parent = button,
		})
		New("UICorner", { CornerRadius = UDim.new(0, 10), Parent = pill })
		local content = New("Frame", {
			Position = UDim2.fromOffset(8, 0),
			Size = UDim2.new(1, -16, 1, 0),
			BackgroundTransparency = 1,
			Parent = button,
		})
		New("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
			Parent = content,
		})
		if Tab.Icon then
			New("ImageLabel", {
				Size = UDim2.fromOffset(16, 16),
				BackgroundTransparency = 1,
				Image = Tab.Icon,
				ImageColor3 = Palette.SubText,
				Parent = content,
			})
		end
		local label = New("TextLabel", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 0, 16),
			Font = Enum.Font.GothamMedium,
			Text = Tab.Name,
			TextSize = 13,
			TextColor3 = Palette.SubText,
			Parent = content,
		})
		Tab.Button = button
		Tab.Pill = pill
		Tab.Label = label

		button.MouseEnter:Connect(function()
			if not pill.Visible then
				label.TextTransparency = 0.25
			end
		end)
		button.MouseLeave:Connect(function()
			if not pill.Visible then
				label.TextTransparency = 0
			end
		end)
		button.MouseButton1Click:Connect(function()
			Tab:Select()
		end)

		function Tab:Select()
			for _, other in ipairs(Window.Tabs) do
				other.Pill.Visible = false
				other.Label.TextColor3 = Palette.SubText
				other.Page.Visible = false
			end
			pill.Visible = true
			label.TextColor3 = Palette.White
			page.Visible = true
			Window.ActiveTab = Tab
			headerTitle.Text = string.upper(Tab.Name)
			pageSearch.Text = ""
			ApplySearch("")
			page.CanvasPosition = Vector2.new(0, 0)
		end

		function Tab:CreateHeroModule(heroOptions)
			return BuildHeroModule(Tab, heroOptions)
		end

		function Tab:CreateBentoRow()
			Tab.CurrentRow = BuildBentoRow(Tab)
			return Tab.CurrentRow
		end

		function Tab:CreateCard(cardOptions)
			cardOptions = cardOptions or {}
			if cardOptions.FullWidth then
				return BuildCard(Tab, nil, cardOptions)
			end
			if not Tab.CurrentRow or #Tab.CurrentRow.Cards >= 2 then
				Tab:CreateBentoRow()
			end
			return BuildCard(Tab, Tab.CurrentRow, cardOptions)
		end

		local function DirectContainer()
			return BuildCard(Tab, nil, {})
		end

		function Tab:CreateToggle(controlOptions)
			return BuildToggle(DirectContainer(), controlOptions)
		end
		function Tab:CreateSlider(controlOptions)
			return BuildSlider(DirectContainer(), controlOptions)
		end
		function Tab:CreateRangeSlider(controlOptions)
			return BuildRangeSlider(DirectContainer(), controlOptions)
		end
		function Tab:CreateSegmented(controlOptions)
			return BuildSegmented(DirectContainer(), controlOptions)
		end
		function Tab:CreateColorpicker(controlOptions)
			return BuildColorpicker(DirectContainer(), controlOptions)
		end
		function Tab:CreateDropdown(controlOptions)
			return BuildDropdown(DirectContainer(), controlOptions)
		end
		function Tab:CreateKeybind(controlOptions)
			return BuildKeybind(DirectContainer(), controlOptions)
		end
		function Tab:CreateInput(controlOptions)
			return BuildInput(DirectContainer(), controlOptions)
		end
		function Tab:CreateButton(controlOptions)
			return BuildButton(DirectContainer(), controlOptions)
		end
		function Tab:CreateParagraph(controlOptions)
			return BuildParagraph(DirectContainer(), controlOptions)
		end

		table.insert(Window.Tabs, Tab)
		if #Window.Tabs == 1 then
			Tab:Select()
		end
		return Tab
	end

	return Window
end

local NotifyGui = nil
local NotifyList = nil

function Kuro:Notify(options)
	options = options or {}
	if not NotifyGui then
		NotifyGui = CreateScreenGui()
		NotifyGui.DisplayOrder = 1000
		table.insert(Kuro.Instances, NotifyGui)
		NotifyList = New("Frame", {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -16, 1, -16),
			Size = UDim2.new(0, 320, 0.55, 0),
			BackgroundTransparency = 1,
			Parent = NotifyGui,
		})
		New("UIListLayout", {
			Padding = UDim.new(0, 8),
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = NotifyList,
		})
	end
	local note = New("CanvasGroup", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Palette.Window,
		BackgroundTransparency = 0.06,
		GroupTransparency = 1,
		Parent = NotifyList,
	})
	New("UICorner", { CornerRadius = UDim.new(0, 14), Parent = note })
	New("UIStroke", { Color = Palette.Stroke, Transparency = 0.88, Parent = note })
	local inner = New("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.new(0, 60, 0, 0),
		BackgroundTransparency = 1,
		Parent = note,
	})
	New("UIPadding", {
		PaddingTop = UDim.new(0, 12),
		PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
		Parent = inner,
	})
	New("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder, Parent = inner })
	New("TextLabel", {
		Size = UDim2.new(1, 0, 0, 16),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		Text = options.Title or "Kuro",
		TextSize = 13,
		TextColor3 = Palette.White,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		LayoutOrder = 1,
		Parent = inner,
	})
	if options.Content and options.Content ~= "" then
		New("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = Enum.Font.Gotham,
			Text = options.Content,
			TextSize = 11,
			TextColor3 = Palette.SubText,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 2,
			Parent = inner,
		})
	end
	local alive = true
	local function Dismiss()
		if not alive then
			return
		end
		alive = false
		Tween(note, 0.22, { GroupTransparency = 1 })
		task.delay(0.24, function()
			note:Destroy()
		end)
	end
	note.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			Dismiss()
		end
	end)
	Tween(note, 0.28, { GroupTransparency = 0 })
	Tween(inner, 0.32, { Position = UDim2.new(0, 0, 0, 0) })
	task.delay(options.Duration or 4, Dismiss)
end

local IslandState = { Gui = nil, Pill = nil, Label = nil, Dot = nil, Pulse = nil }

function Kuro:SetDynamicIsland(active, text)
	if active then
		if not IslandState.Gui then
			local islandGui = CreateScreenGui()
			islandGui.DisplayOrder = 1001
			table.insert(Kuro.Instances, islandGui)
			IslandState.Gui = islandGui
			local pill = New("CanvasGroup", {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -20),
				Size = UDim2.new(0, 0, 0, 38),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundColor3 = Color3.fromRGB(18, 20, 25),
				BackgroundTransparency = 0.06,
				GroupTransparency = 1,
				Visible = false,
				Parent = islandGui,
			})
			New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = pill })
			New("UIStroke", { Color = Palette.Stroke, Transparency = 0.88, Parent = pill })
			local row = New("Frame", {
				Size = UDim2.new(1, 0, 1, 0),
				BackgroundTransparency = 1,
				Parent = pill,
			})
			New("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 10),
				Parent = row,
			})
			New("UIPadding", { PaddingLeft = UDim.new(0, 18), PaddingRight = UDim.new(0, 18), Parent = row })
			local dot = New("Frame", {
				Size = UDim2.fromOffset(8, 8),
				BackgroundColor3 = Palette.GreenLight,
				Parent = row,
			})
			New("UICorner", { CornerRadius = UDim.new(1, 0), Parent = dot })
			local label = New("TextLabel", {
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.new(0, 0, 0, 20),
				Font = Enum.Font.GothamMedium,
				TextSize = 12,
				TextColor3 = Palette.White,
				Text = "KURO",
				Parent = row,
			})
			IslandState.Pill = pill
			IslandState.Dot = dot
			IslandState.Label = label
			IslandState.Pulse = TweenService:Create(dot, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.55 })
		end
		IslandState.Label.Text = text or "KURO • Active"
		IslandState.Pill.Visible = true
		IslandState.Pill.Position = UDim2.new(0.5, 0, 1, 30)
		IslandState.Pill.GroupTransparency = 1
		Tween(IslandState.Pill, 0.35, { GroupTransparency = 0, Position = UDim2.new(0.5, 0, 1, -20) })
		IslandState.Pulse:Play()
	else
		if IslandState.Pill then
			IslandState.Pulse:Pause()
			Tween(IslandState.Pill, 0.25, { GroupTransparency = 1, Position = UDim2.new(0.5, 0, 1, 30) })
			task.delay(0.3, function()
				IslandState.Pill.Visible = false
			end)
		end
	end
end

function Kuro:SaveConfig(name, window)
	window = window or Kuro.Windows[1]
	if not window then
		return false
	end
	name = tostring(name or "default")
	if name == "" then
		name = "default"
	end
	name = string.gsub(name, "[^%w%-%_%.]", "_")
	local data = {}
	for flag, entry in pairs(Kuro.Flags) do
		if entry.Window == window then
			data[flag] = SerializeValue(entry.Value)
		end
	end
	local payload = HttpService:JSONEncode(data)
	local path = window.ConfigFolder .. "/" .. name .. ".json"
	if FSOK then
		if not isfolder(window.ConfigFolder) then
			pcall(makefolder, window.ConfigFolder)
		end
		local ok = pcall(writefile, path, payload)
		if not ok then
			Kuro:Notify({ Title = "Kuro", Content = "Executor blocked writing the config file." })
			return false
		end
		return true
	end
	Kuro.MemoryConfigs[name] = payload
	return true
end

function Kuro:LoadConfig(name, window)
	window = window or Kuro.Windows[1]
	if not window then
		return false
	end
	name = tostring(name or "default")
	if name == "" then
		name = "default"
	end
	local path = window.ConfigFolder .. "/" .. name .. ".json"
	local payload = nil
	if FSOK and isfile(path) then
		local ok, content = pcall(readfile, path)
		if ok then
			payload = content
		end
	else
		payload = Kuro.MemoryConfigs[name]
	end
	if not payload then
		return false
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(payload)
	end)
	if not ok or type(data) ~= "table" then
		return false
	end
	for flag, value in pairs(data) do
		local entry = Kuro.Flags[flag]
		if entry and entry.Set and entry.Window == window then
			pcall(function()
				entry.Set(DeserializeValue(value))
			end)
		end
	end
	return true
end

function Kuro:DeleteConfig(name, window)
	window = window or Kuro.Windows[1]
	if not window then
		return false
	end
	name = tostring(name or "default")
	if name == "" then
		name = "default"
	end
	local path = window.ConfigFolder .. "/" .. name .. ".json"
	if FSOK and isfile(path) then
		local ok = pcall(function()
			delfile(path)
		end)
		return ok
	end
	Kuro.MemoryConfigs[name] = nil
	return true
end

function Kuro:GetConfigs(window)
	window = window or Kuro.Windows[1]
	local names = {}
	if not window then
		return names
	end
	if FSOK and isfolder(window.ConfigFolder) then
		local ok, files = pcall(listfiles, window.ConfigFolder)
		if ok and files then
			for _, file in ipairs(files) do
				local fileName = string.match(file, "([^/\\]+)%.json$")
				if fileName then
					table.insert(names, fileName)
				end
			end
		end
	else
		for name in pairs(Kuro.MemoryConfigs) do
			table.insert(names, name)
		end
	end
	table.sort(names)
	return names
end

function Kuro:Destroy()
	for _, connection in ipairs(Kuro.Connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	for _, instance in ipairs(Kuro.Instances) do
		pcall(function()
			instance:Destroy()
		end)
	end
	for _, window in ipairs(Kuro.Windows) do
		window.Destroyed = true
	end
	if IslandState.Pulse then
		pcall(function()
			IslandState.Pulse:Cancel()
		end)
	end
	Kuro.Connections = {}
	Kuro.Instances = {}
	Kuro.Flags = {}
	Kuro.Windows = {}
	Kuro.MemoryConfigs = {}
	IslandState.Gui = nil
	IslandState.Pill = nil
	IslandState.Label = nil
	IslandState.Dot = nil
	IslandState.Pulse = nil
	NotifyGui = nil
	NotifyList = nil
	ActiveDrag = nil
end

local Window = Kuro:CreateWindow({
	Name = "KURO",
	Subtitle = "v1.0",
	ConfigFolder = "KuroConfigs",
	ToggleKey = Enum.KeyCode.RightShift,
})

local Combat = Window:CreateTab({ Name = "Combat" })
local Visuals = Window:CreateTab({ Name = "Visuals" })
local PlayerTab = Window:CreateTab({ Name = "Player" })
local World = Window:CreateTab({ Name = "World" })
local SettingsTab = Window:CreateTab({ Name = "Settings" })

local AutoParry = Combat:CreateHeroModule({
	Name = "Auto Parry",
	Description = "Predicts incoming attacks and parries inside the optimal distance window.",
	Tag = "Signature",
	Default = false,
	Keybind = Enum.KeyCode.F,
	MobileButton = true,
	Flag = "AutoParry",
	Callback = function(value)
		Kuro:SetDynamicIsland(value, "KURO • Auto Parry Active")
		if value then
			Kuro:Notify({ Title = "Auto Parry", Content = "Enabled. Prediction is now live." })
		else
			Kuro:Notify({ Title = "Auto Parry", Content = "Disabled." })
		end
	end,
})

AutoParry:CreateSlider({
	Name = "Prediction Window",
	Min = 0.05,
	Max = 0.5,
	Default = 0.18,
	Increment = 0.01,
	Suffix = "s",
	Flag = "ParryPrediction",
})

AutoParry:CreateToggle({
	Name = "Face Target",
	Default = true,
	Flag = "ParryFaceTarget",
})

local GridTop = Combat:CreateBentoRow()
local DistanceCard = GridTop:CreateCard({ Title = "Parry Distance" })
DistanceCard:CreateSlider({
	Name = "Distance",
	Min = 5,
	Max = 60,
	Default = 22,
	Increment = 0.5,
	Suffix = " studs",
	ShowStepper = true,
	Flag = "ParryDistance",
})
local DelayCard = GridTop:CreateCard({ Title = "Delay Range" })
DelayCard:CreateRangeSlider({
	Name = "Delay",
	Min = 0,
	Max = 1,
	DefaultMin = 0.05,
	DefaultMax = 0.18,
	Increment = 0.01,
	Suffix = "s",
	Flag = "ParryDelay",
})

local GridBottom = Combat:CreateBentoRow()
local PriorityCard = GridBottom:CreateCard({ Title = "Target Priority" })
PriorityCard:CreateSegmented({
	Name = "Priority",
	Options = { "Closest", "Velocity", "Fastest" },
	Default = "Closest",
	Flag = "TargetPriority",
})
local TracerCard = GridBottom:CreateCard({ Title = "Tracer Color" })
TracerCard:CreateColorpicker({
	Name = "Tracer",
	Default = Color3.fromRGB(94, 148, 255),
	Presets = {
		Color3.fromRGB(94, 148, 255),
		Color3.fromRGB(255, 95, 86),
		Color3.fromRGB(52, 199, 89),
		Color3.fromRGB(255, 214, 82),
		Color3.fromRGB(255, 255, 255),
	},
	Flag = "TracerColor",
})

local Highlights = Visuals:CreateCard({ Title = "Highlights" })
Highlights:CreateToggle({ Name = "Player ESP", Description = "Draw boxes around every player.", Default = true, Flag = "PlayerESP" })
Highlights:CreateToggle({ Name = "Name Tags", Default = false, Flag = "NameTags" })
Highlights:CreateColorpicker({ Name = "Box Color", Default = Color3.fromRGB(255, 255, 255), Flag = "ESPBoxColor" })
local Effects = Visuals:CreateCard({ Title = "Effects" })
Effects:CreateToggle({ Name = "Tracers", Default = false, Flag = "Tracers" })
Effects:CreateDropdown({ Name = "Tracer Origin", Options = { "Top", "Center", "Bottom" }, Default = "Bottom", Flag = "TracerOrigin" })
Visuals:CreateToggle({ Name = "Full Bright", Default = false, Flag = "FullBright" })

local Movement = PlayerTab:CreateCard({ Title = "Movement" })
Movement:CreateSlider({ Name = "Walk Speed", Min = 16, Max = 100, Default = 16, Increment = 1, Suffix = " spd", Flag = "WalkSpeed" })
Movement:CreateSlider({ Name = "Jump Power", Min = 50, Max = 200, Default = 50, Increment = 1, Suffix = " jp", Flag = "JumpPower" })
Movement:CreateKeybind({
	Name = "Speed Boost",
	Description = "Hold to double your walk speed.",
	Default = Enum.KeyCode.Q,
	Mode = "Hold",
	Flag = "SpeedBoost",
})
PlayerTab:CreateToggle({ Name = "Infinite Jump", Default = false, Flag = "InfiniteJump" })
PlayerTab:CreateInput({ Name = "Chat Prefix", Placeholder = "Enter a prefix...", Default = "/", Flag = "ChatPrefix" })
PlayerTab:CreateParagraph({ Title = "Note", Text = "Movement changes apply locally and reset when your character respawns." })

local Environment = World:CreateCard({ Title = "Environment" })
Environment:CreateDropdown({ Name = "Time of Day", Options = { "Dawn", "Day", "Dusk", "Night" }, Default = "Day", Flag = "TimeOfDay" })
Environment:CreateSegmented({ Name = "Weather", Options = { "Clear", "Rain", "Snow" }, Default = "Clear", Flag = "Weather" })
Environment:CreateDropdown({
	Name = "Whitelist",
	Options = { "Steve", "Alex", "Notch", "Herobrine", "Villager" },
	Multi = true,
	Searchable = true,
	Flag = "WorldWhitelist",
})
World:CreateSlider({ Name = "Field of View", Min = 60, Max = 120, Default = 70, Increment = 1, Suffix = " fov", Flag = "FieldOfView" })

local ConfigCard = SettingsTab:CreateCard({ Title = "Configuration" })
local ConfigNameInput = ConfigCard:CreateInput({ Name = "Config Name", Placeholder = "default", Default = "" })
local ConfigList = ConfigCard:CreateDropdown({ Name = "Saved Configs", Options = Kuro:GetConfigs() })

local function RefreshConfigList()
	ConfigList.SetOptions(Kuro:GetConfigs())
end

ConfigCard:CreateButton({
	Name = "Save Config",
	Callback = function()
		local name = ConfigNameInput.Get()
		if name == "" then
			name = "default"
		end
		Kuro:SaveConfig(name)
		RefreshConfigList()
		Kuro:Notify({ Title = "Configuration", Content = "Saved " .. name .. "." })
	end,
})

ConfigCard:CreateButton({
	Name = "Load Config",
	Callback = function()
		local name = ConfigNameInput.Get()
		local picked = ConfigList.Get()
		if picked then
			name = picked
		end
		if name == "" then
			name = "default"
		end
		local ok = Kuro:LoadConfig(name)
		if ok then
			Kuro:Notify({ Title = "Configuration", Content = "Loaded " .. name .. "." })
		else
			Kuro:Notify({ Title = "Configuration", Content = "No saved config named " .. name .. "." })
		end
	end,
})

ConfigCard:CreateButton({
	Name = "Delete Config",
	Callback = function()
		local name = ConfigNameInput.Get()
		local picked = ConfigList.Get()
		if picked then
			name = picked
		end
		if name == "" then
			name = "default"
		end
		Kuro:DeleteConfig(name)
		RefreshConfigList()
		Kuro:Notify({ Title = "Configuration", Content = "Deleted " .. name .. "." })
	end,
})

local InterfaceCard = SettingsTab:CreateCard({ Title = "Interface" })
InterfaceCard:CreateKeybind({
	Name = "Toggle Interface",
	Description = "Right-click the key pill to switch between Toggle and Hold.",
	Default = Enum.KeyCode.RightControl,
	Mode = "Toggle",
	Flag = "KuroUIToggle",
	Callback = function()
		Window:Toggle()
	end,
})
InterfaceCard:CreateParagraph({
	Title = "Kuro UI v1.0",
	Text = "Apple inspired split sheet interface. Press Right Shift to toggle, drag the sidebar or header to move it, and use the traffic lights to unload, minimize, or expand.",
})
SettingsTab:CreateButton({
	Name = "Unload Kuro",
	Callback = function()
		Kuro:Destroy()
	end,
})

task.delay(0.5, function()
	Kuro:Notify({ Title = "Kuro UI", Content = "Loaded. Press Right Shift to toggle the interface." })
end)

return Kuro
