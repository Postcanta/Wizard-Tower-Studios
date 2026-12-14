--!strict
-- The dueling circle on this player's screen (P10h). Owner: A. Lays DuelCircle's art over the arena floor as
-- SurfaceGuis on invisible parts of this client's own, puts a seal on every slot marker in Workspace.Arena (so the
-- art lines up with where fighters really stand), and animates each seal every frame from what the screen shows: who
-- stands where, the card being aimed and who is casting. Outside a battle it rests, dim. Nothing here changes a battle.
-- P12: one per dueling circle (DuelCircles), each on its own markers (ArenaView.circleRoot). While a battle in it can
-- be joined, its free players' seals pulse gold; when every seal is held, onlookers see a quiet "Battle Full".

local Workspace = game:GetService("Workspace")
local ArenaView = require("./ArenaView")
local BattleRules = require("@game/ReplicatedStorage/Shared/Spells/BattleRules")

local ArenaBlueprint = require("@game/ReplicatedStorage/Shared/Art/ArenaBlueprint")
local ArenaLayout = require("@game/ReplicatedStorage/Shared/Art/ArenaLayout")
local AssetRegistry = require("@game/ReplicatedStorage/Shared/Art/AssetRegistry")
local CombatTypes = require("@game/ReplicatedStorage/Shared/CombatTypes")
local DuelCircle = require("@game/ReplicatedStorage/Shared/Art/DuelCircle")
local EffectPlan = require("@game/ReplicatedStorage/Shared/Art/EffectPlan")

type Seal = {
	team: DuelCircle.Team,
	slot: number,
	order: number, -- when it lights as a battle opens
	gui: SurfaceGui,
	glow: ImageLabel,
	ring: ImageLabel,
	star: ImageLabel,
	color: Color3,
	starColor: Color3,
	alpha: number,
	glowLevel: number,
	scale: number,
	turn: number,
	starTurn: number,
	phase: number, -- its own breathing, so the seals never pulse together
}

export type CircleView = {
	folder: Folder?,
	floor: { ImageLabel },
	runes: ImageLabel?,
	seals: { Seal },
	runeTurn: number,
	floorAlpha: number,
	battleId: string?,
	entryAt: number,
	casts: { { id: string, at: number, draw: number } },
	last: number?,
	circleId: string?, -- P12
	full: BillboardGui?, -- P12: "Battle Full" over the center
}

export type Frame = {
	now: number,
	shown: CombatTypes.BattleSnapshot?,
	targets: { [string]: boolean }?, -- valid targets of the card being aimed (nil when none is)
	hover: string?, -- the participant being pointed at
	reduce: boolean,
	watching: boolean?, -- P12: this player only watches this battle (shows "Battle Full" when it is)
}

local CircleView = {}

-- Content ids by texture key. Empty: AssetRegistry's (once uploaded). Previews in Studio put rbxasset:// paths here.
CircleView.Content = {} :: { [string]: string }

local function content(key: string): string?
	return CircleView.Content[key] or AssetRegistry.contentId(key)
end

function CircleView.new(circleId: string?): CircleView
	return {
		circleId = circleId,
		full = nil,
		folder = nil,
		floor = {},
		runes = nil,
		seals = {},
		runeTurn = 0,
		floorAlpha = DuelCircle.Floor.idleAlpha,
		battleId = nil,
		entryAt = -math.huge,
		casts = {},
		last = nil,
	}
end

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

local function flatPart(name: string, width: number, at: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(width, 0.02, width)
	part.CFrame = CFrame.new(at - Vector3.new(0, 0.01, 0)) -- its top face at `at`
	part.Parent = parent
	return part
end

local function surface(part: BasePart): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 0 -- the art glows: unlit, like neon
	gui.Brightness = 1
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.ClipsDescendants = false
	gui.Parent = part
	return gui
end

local function image(parent: Instance, id: string, size: number, x: number, y: number, rotation: number): ImageLabel
	local label = Instance.new("ImageLabel")
	label.BackgroundTransparency = 1
	label.Image = id
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Size = UDim2.fromScale(size, size)
	label.Position = UDim2.fromScale(x, y)
	label.Rotation = rotation
	label.Parent = parent
	return label
end

local function cell(label: ImageLabel, name: string)
	local c = (DuelCircle.SealCells :: any)[name]
	label.ImageRectOffset = Vector2.new(c.x, c.y)
	label.ImageRectSize = Vector2.new(DuelCircle.CellSize, DuelCircle.CellSize)
end

local function marker(arena: Instance, team: string, slot: number): BasePart?
	local found = arena:FindFirstChild(ArenaBlueprint.slotMarkerName(team, slot), true)
	return if found and found:IsA("BasePart") then found else nil
end

-- Builds the circle once the arena, its markers and the textures are there. False while something is missing.
local function build(view: CircleView): boolean
	local arena = ArenaView.circleRoot(view.circleId) -- P12
	local center = arena and arena:FindFirstChild("Center", true)
	local baseId, runesId, sealsId =
		content(DuelCircle.Textures.base), content(DuelCircle.Textures.runes), content(DuelCircle.Textures.seals)
	if not (arena and center and center:IsA("BasePart") and baseId and runesId and sealsId) then
		return false
	end
	local markers = {}
	for _, seal in ArenaLayout.Seals do
		local m = marker(arena, seal.team, seal.slot)
		if not m then
			return false -- not streamed in yet
		end
		table.insert(markers, { seal = seal, at = m.Position })
	end

	local folder = Instance.new("Folder")
	folder.Name = "DuelCircle"
	local floorY = center.Position.Y
	local o = center.Position
	local width = DuelCircle.ArtHalf * 2
	local lift = DuelCircle.Lift

	-- The rune band turns under the base; the base is four turns of one quarter (the center at its corner).
	local runesGui = surface(flatPart("Runes", width, Vector3.new(o.X, floorY + lift.runes, o.Z), folder))
	view.runes = image(runesGui, runesId, 1, 0.5, 0.5, 0)
	local baseGui = surface(flatPart("Base", width, Vector3.new(o.X, floorY + lift.base, o.Z), folder))
	view.floor = {
		image(baseGui, baseId, 0.5, 0.75, 0.25, 0),
		image(baseGui, baseId, 0.5, 0.75, 0.75, 90),
		image(baseGui, baseId, 0.5, 0.25, 0.75, 180),
		image(baseGui, baseId, 0.5, 0.25, 0.25, 270),
	}

	view.seals = {}
	for i, entry in markers do
		local seal = entry.seal
		local at = Vector3.new(entry.at.X, floorY + lift.seals, entry.at.Z)
		local gui = surface(flatPart(`Seal_{seal.team}_{seal.slot}`, DuelCircle.SealHalf * 2, at, folder))
		local glow = image(gui, sealsId, 1, 0.5, 0.5, 0)
		cell(glow, "glow")
		local ring = image(gui, sealsId, 1, 0.5, 0.5, 0)
		cell(ring, if seal.team == "Players" then "Player" else "Enemy")
		local star = image(gui, sealsId, 1, 0.5, 0.5, 0)
		cell(star, "star")
		local rest = DuelCircle.look(seal.team, nil, nil)
		table.insert(view.seals, {
			team = seal.team,
			slot = seal.slot,
			order = i,
			gui = gui,
			glow = glow,
			ring = ring,
			star = star,
			color = hex(rest.color),
			starColor = hex(rest.star),
			alpha = rest.alpha,
			glowLevel = rest.glow,
			scale = 1,
			turn = (i * 37) % 360,
			starTurn = 0,
			phase = i * 1.7,
		})
	end
	-- P12: "Battle Full", over the circle, for those watching a battle every seal of which is held.
	local full = Instance.new("BillboardGui")
	full.Name = "BattleFull"
	full.Size = UDim2.fromOffset(160, 34)
	full.StudsOffsetWorldSpace = Vector3.new(0, 9, 0)
	full.MaxDistance = 140
	full.LightInfluence = 0
	full.Enabled = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = hex("#141626")
	label.BackgroundTransparency = 0.35
	label.TextColor3 = hex("#F2E8D5")
	label.TextTransparency = 0.1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 16
	label.Text = "Battle Full"
	label.Parent = full
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = label
	full.Adornee = center
	full.Parent = folder
	view.full = full
	folder.Parent = Workspace
	view.folder = folder
	return true
end

-- P12: the players' seals nobody holds in this battle (nil outside one), and whether it takes joiners now.
local function openSeals(shown: CombatTypes.BattleSnapshot?): ({ [number]: boolean }?, boolean)
	if not shown or shown.phase == "Cleanup" or shown.phase == "Finished" then
		return nil, false
	end
	local free: { [number]: boolean } = {}
	for slot = 1, BattleRules.MaxPlayers do
		free[slot] = true
	end
	for _, p in shown.participants do
		if p.team == "Players" then
			free[p.slot] = nil
		end
	end
	for _, join in shown.joining or {} do
		free[join.slot] = nil
	end
	return free, shown.joinable == true
end

-- A round is about to play (same plan and clock as SpellEffects): remember when each caster draws their glyph.
function CircleView.play(view: CircleView, batch: CombatTypes.PresentationBatch, startAt: number, reduce: boolean)
	if batch.battleId ~= view.battleId then
		return
	end
	local cues = EffectPlan.plan(batch.events, { reduceMotion = reduce })
	for _, cue in cues do
		if cue.effect == "Rune" and cue.fromId then
			table.insert(view.casts, { id = cue.fromId, at = startAt + cue.at, draw = cue.drawSeconds or 0 })
		end
	end
end

local function occupants(shown: CombatTypes.BattleSnapshot?): { [string]: CombatTypes.ParticipantPublic }
	local byKey = {}
	if shown then
		for _, p in shown.participants do
			byKey[`{p.team}:{p.slot}`] = p
		end
	end
	return byKey
end

-- Every frame: build when it can, then ease each seal toward its look and turn the rings.
function CircleView.step(view: CircleView, frame: Frame)
	if not view.folder or not view.folder.Parent then
		view.folder = nil
		if not build(view) then
			return
		end
	end
	local now = frame.now
	local dt = math.clamp(now - (view.last or now), 0, 0.1)
	view.last = now
	local F = DuelCircle.Floor
	local shown = frame.shown
	local battleId = shown and shown.battleId
	if battleId ~= view.battleId then
		view.battleId = battleId
		view.entryAt = if battleId then now else -math.huge
		view.casts = {}
	end
	local motion = if frame.reduce then 0 else 1
	local ease = 1 - math.exp(-F.smoothing * dt)

	-- Floor: brightens as a battle opens, the rune band spinning up and settling.
	local inBattle = battleId ~= nil
	local floorTarget = if inBattle then 1 else F.idleAlpha
	view.floorAlpha += (floorTarget - view.floorAlpha) * (1 - math.exp(-dt * 3 / F.entrySeconds))
	local sinceEntry = now - view.entryAt
	local spin = F.runeSpin + (if sinceEntry < 4 then F.entrySpin * math.exp(-sinceEntry / 0.6) else 0)
	view.runeTurn = (view.runeTurn + spin * dt * motion) % 360
	for _, label in view.floor do
		label.ImageTransparency = 1 - view.floorAlpha
	end
	if view.runes then
		view.runes.Rotation = view.runeTurn
		view.runes.ImageTransparency = 1 - view.floorAlpha
	end

	-- Casts that have finished are dropped.
	for i = #view.casts, 1, -1 do
		local c = view.casts[i]
		if now > c.at + c.draw + 1 then
			table.remove(view.casts, i)
		end
	end

	local byKey = occupants(shown)
	local free, joinable = openSeals(shown)
	local isFull = free ~= nil and next(free) == nil
	if view.full then
		view.full.Enabled = isFull and frame.watching == true
	end
	local held: { [number]: boolean } = {}
	for _, join in (shown and shown.joining) or {} do
		held[join.slot] = true
	end
	for _, seal in view.seals do
		local p = byKey[`{seal.team}:{seal.slot}`]
		local lit = now >= view.entryAt + seal.order * F.sealStagger
		local occupant = if p and lit then { school = p.school, fallen = p.health <= 0 } else nil
		local cast = 0
		if p then
			for _, c in view.casts do
				if c.id == p.id then
					cast = math.max(cast, DuelCircle.castGlow(now - c.at, c.draw))
				end
			end
		end
		if not p and seal.team == "Players" and held[seal.slot] then
			occupant = { school = nil, fallen = false } -- P12: held by a player about to join
		end
		local look = DuelCircle.look(seal.team, occupant, {
			target = p ~= nil and frame.targets ~= nil and frame.targets[p.id] == true,
			hover = p ~= nil and frame.hover == p.id,
			cast = cast,
		})
		-- P12: a seal another wizard can take pulses gold (dim once the battle is full or closed to joiners).
		local open = seal.team == "Players" and not p and not held[seal.slot] and free ~= nil and free[seal.slot]
		if open and joinable then
			look = table.clone(look)
			look.color, look.star = "#E3B341", "#F2E8D5"
			look.alpha = math.max(look.alpha, 0.85)
			look.glow = math.max(look.glow, 0.9)
			look.pulse, look.pulseRate = 0.35, 0.6
		end
		seal.color = seal.color:Lerp(hex(look.color), ease)
		seal.starColor = seal.starColor:Lerp(hex(look.star), ease)
		seal.alpha += (look.alpha - seal.alpha) * ease
		seal.glowLevel += (look.glow - seal.glowLevel) * (if cast > 1 then 1 else ease) -- the release flash is instant
		seal.scale += (look.scale - seal.scale) * ease
		seal.turn = (seal.turn + look.spin * dt * motion) % 360
		seal.starTurn = (seal.starTurn - look.spin * 0.25 * dt * motion) % 360
		local breath = 1 + look.pulse * motion * math.sin(now * look.pulseRate * math.pi * 2 + seal.phase)
		local glow = seal.glowLevel * breath
		seal.ring.ImageColor3 = seal.color
		seal.ring.ImageTransparency = 1 - seal.alpha
		seal.ring.Rotation = seal.turn
		seal.star.ImageColor3 = seal.starColor
		seal.star.ImageTransparency = 1 - seal.alpha
		seal.star.Rotation = seal.starTurn
		seal.glow.ImageColor3 = seal.color
		seal.glow.ImageTransparency = 1 - math.clamp(glow, 0, 1) * seal.alpha
		seal.gui.Brightness = 1 + 1.2 * math.max(0, glow - 0.8)
		local size = UDim2.fromScale(seal.scale, seal.scale)
		seal.ring.Size = size
		seal.star.Size = size
		local halo = seal.scale * (1 + 0.04 * math.max(0, glow - 1)) -- the flash swells the halo a little
		seal.glow.Size = UDim2.fromScale(halo, halo)
	end
end

return CircleView
