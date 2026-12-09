local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local lp = Players.LocalPlayer

local state = {
	esp = true,
	autoGun = false,
	autoShoot = false,
	antiHit = true,
	flingMurderer = false,
	flingSheriff = false,
	tpTool = false,
	antiFling = true,
	antiVoid = true,
	speed = false,
	fly = false,
	infJump = false,
	walkFling = false,
	flyFling = false,
	huntFling = false,
	flingAll = false,
	viewPlayer = false,
	headSit = false,
	orbitPlayer = false,
	menu = true,
	grabbing = false,
	tab = "Player",
	targetQuery = "",
	speedVal = 32,
	walkFlingPow = 15000,
	flyFlingPow = 25000,
	huntFlingPow = 30000,
	flingAllPow = 30000,
	roleFlingPow = 30000,
	orbitSpeed = 10,
}

local highlights = {}
local btns = {}
local gunHL, gunBB, flingConn, antiVoidConn, speedConn, flyConn, bv, bg, jumpConn, wFlingConn, fFlingConn, shootConn, antiHitConn
local viewConn, sitConn, orbitConn
local lastSafeCF = nil
local huntSavedCF = nil
local huntLoopId = 0
local allSavedCF = nil
local allLoopId = 0
local roleSavedCF = nil
local roleLoopId = 0
local camAnchor = nil
local lastShotTime = 0
local lastDodgeTime = 0

local COLORS = {
	Murderer = Color3.fromRGB(255, 55, 65),
	Sheriff = Color3.fromRGB(55, 145, 255),
	Innocent = Color3.fromRGB(55, 215, 115),
	Gun = Color3.fromRGB(255, 200, 45),
}

local function sanitizeScreenEffect(inst)
	if not inst then return end
	if inst:IsA("BlurEffect") or inst:IsA("DepthOfFieldEffect") then
		inst.Enabled = false
	elseif inst:IsA("ColorCorrectionEffect") then
		if inst.Saturation < -0.2 or inst.Contrast > 0.35 or inst.Brightness < -0.2 then
			inst.Enabled = false
		end
	end
end

for _, eff in ipairs(Lighting:GetDescendants()) do
	sanitizeScreenEffect(eff)
end
Lighting.DescendantAdded:Connect(sanitizeScreenEffect)

RunService.RenderStepped:Connect(function()
	local cam = workspace.CurrentCamera
	if not cam then return end
	if cam.FieldOfView ~= 70 then
		cam.FieldOfView = 70
	end
	if cam.CameraType ~= Enum.CameraType.Custom then
		cam.CameraType = Enum.CameraType.Custom
	end
	local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
	if hum and hum.CameraOffset.Magnitude > 0.01 then
		hum.CameraOffset = Vector3.new(0, 0, 0)
	end
	for _, eff in ipairs(cam:GetChildren()) do
		sanitizeScreenEffect(eff)
	end
end)

local function isSafePos(pos)
	if not pos then return false end
	if pos.X ~= pos.X or pos.Y ~= pos.Y or pos.Z ~= pos.Z then return false end
	return math.abs(pos.X) < 12000 and math.abs(pos.Z) < 12000 and pos.Y > -65 and pos.Y < 2500
end

local function isGroundedSpot(pos, char)
	if not isSafePos(pos) then return false end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	if char then table.insert(ignore, char) end
	if camAnchor then table.insert(ignore, camAnchor) end
	params.FilterDescendantsInstances = ignore

	local downResult = workspace:Raycast(pos + Vector3.new(0, 2.5, 0), Vector3.new(0, -14, 0), params)
	return downResult ~= nil
end

local function isValidTarget(tRoot, tHum)
	if not tRoot or not tRoot.Parent or not tHum or tHum.Health <= 0 then return false end
	if not isSafePos(tRoot.Position) then return false end
	local vel = tRoot.Velocity
	if vel.X ~= vel.X or vel.Magnitude >= 220 then return false end
	return true
end

local function syncBtn(key, txt, on, col)
	state[key] = on
	local b = btns[key]
	if b then
		b.Text = txt .. (on and "  •  ON" or "  •  OFF")
		b.BackgroundColor3 = on and col or Color3.fromRGB(32, 33, 41)
		b.TextColor3 = on and Color3.new(1, 1, 1) or Color3.fromRGB(215, 217, 224)
	end
end

local function hasTool(box, name)
	if not box then return false end
	if box:FindFirstChild(name) then return true end
	for _, v in ipairs(box:GetChildren()) do
		if v:IsA("Tool") and string.find(string.lower(v.Name), string.lower(name)) then
			return true
		end
	end
	return false
end

local function getRole(plr)
	local bp = plr:FindFirstChildOfClass("Backpack")
	local ch = plr.Character
	if hasTool(bp, "Knife") or hasTool(ch, "Knife") then return "Murderer" end
	if hasTool(bp, "Gun") or hasTool(ch, "Gun") then return "Sheriff" end
	return "Innocent"
end

local function isRoundLive()
	if #Players:GetPlayers() < 2 then return false end
	local hasMurd, hasSher = false, false
	for _, p in ipairs(Players:GetPlayers()) do
		local r = getRole(p)
		if r == "Murderer" then hasMurd = true end
		if r == "Sheriff" then hasSher = true end
	end
	if hasMurd and hasSher then return true end
	return (gunHL ~= nil and gunHL.Parent ~= nil)
end

local function findPlayerByRole(roleName)
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp and getRole(p) == roleName then
			local tChar = p.Character
			local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart")
			local tHum = tChar and tChar:FindFirstChildOfClass("Humanoid")
			if isValidTarget(tRoot, tHum) then
				return p
			end
		end
	end
	return nil
end

local function isMurdererNear(pos, minDist)
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp and getRole(p) == "Murderer" then
			local tRoot = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			local tHum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if tRoot and tHum and tHum.Health > 0 and (tRoot.Position - pos).Magnitude < minDist then
				return true
			end
		end
	end
	return false
end

local function getHitboxCenter(char, root)
	if not char then return root and root.Position end
	local minVec, maxVec = nil, nil
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			local pos = part.Position
			local half = part.Size * 0.5
			local pMin = pos - half
			local pMax = pos + half
			if not minVec then
				minVec = pMin
				maxVec = pMax
			else
				minVec = Vector3.new(math.min(minVec.X, pMin.X), math.min(minVec.Y, pMin.Y), math.min(minVec.Z, pMin.Z))
				maxVec = Vector3.new(math.max(maxVec.X, pMax.X), math.max(maxVec.Y, pMax.Y), math.max(maxVec.Z, pMax.Z))
			end
		end
	end
	if minVec and maxVec then
		return (minVec + maxVec) * 0.5
	end
	return root and root.Position
end

local function isGunTool(item)
	if not item or not item:IsA("Tool") or item.Name == "TP Tool" then return false end
	local lowerName = string.lower(item.Name)
	return string.find(lowerName, "gun") or string.find(lowerName, "revolver") or string.find(lowerName, "pistol") or item:FindFirstChild("Handle") ~= nil
end

local function equipAndGetGun()
	local ch = lp.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not ch or not hum or hum.Health <= 0 then return nil end

	for _, item in ipairs(ch:GetChildren()) do
		if isGunTool(item) then
			return item
		end
	end

	local bp = lp:FindFirstChildOfClass("Backpack")
	if bp then
		for _, item in ipairs(bp:GetChildren()) do
			if isGunTool(item) then
				pcall(function()
					hum:EquipTool(item)
				end)
				return item
			end
		end
	end
	return nil
end

local function getActiveMurdererTarget()
	local bestPlr, bestCenter, bestDist = nil, nil, math.huge
	local myRoot = lp.Character and lp.Character:FindFirstChild("HumanoidRootPart")
	local origin = myRoot and myRoot.Position or Vector3.new(0, 0, 0)

	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp and p.Character and getRole(p) == "Murderer" then
			local tChar = p.Character
			local tRoot = tChar:FindFirstChild("HumanoidRootPart")
			local tHum = tChar:FindFirstChildOfClass("Humanoid")
			if tRoot and tHum and tHum.Health > 0 and isSafePos(tRoot.Position) then
				local center = getHitboxCenter(tChar, tRoot)
				if center and isSafePos(center) then
					local d = (center - origin).Magnitude
					if d < bestDist then
						bestDist = d
						bestPlr = p
						bestCenter = center
					end
				end
			end
		end
	end
	return bestPlr, bestCenter
end

local function aimCameraAtCenter(centerPos)
	local cam = workspace.CurrentCamera
	if not cam or not centerPos then return end
	local camPos = cam.CFrame.Position
	if (centerPos - camPos).Magnitude > 0.2 then
		cam.CFrame = CFrame.lookAt(camPos, centerPos)
	end
end

local function triggerGunOnce(tool)
	if not tool or not tool.Parent then return end
	task.spawn(function()
		pcall(function()
			tool:Activate()
		end)
	end)
end

local function setAutoShoot(on)
	syncBtn("autoShoot", "Auto Shoot (Red)", on, Color3.fromRGB(225, 58, 72))
	if shootConn then shootConn:Disconnect() shootConn = nil end
	if not on then return end

	shootConn = RunService.Heartbeat:Connect(function()
		if not state.autoShoot then return end

		local ch = lp.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then return end

		local targetPlr, hitboxCenter = getActiveMurdererTarget()
		if not targetPlr or not hitboxCenter then return end

		local tool = equipAndGetGun()
		if not tool then return end

		aimCameraAtCenter(hitboxCenter)

		local now = tick()
		if now - lastShotTime >= 0.11 then
			lastShotTime = now
			triggerGunOnce(tool)
		end
	end)
end

local function getThrownKnifeDangerDir(myPos)
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("BasePart") then
			local n = string.lower(obj.Name)
			if string.find(n, "knife") or string.find(n, "blade") or string.find(n, "dagger") then
				local vel = obj.Velocity
				if vel.Magnitude > 22 then
					local toMe = myPos - obj.Position
					local dist = toMe.Magnitude
					if dist > 0.2 and dist < 38 then
						local dirToMe = toMe.Unit
						local velDir = vel.Unit
						if velDir:Dot(dirToMe) > 0.6 then
							local perp = Vector3.new(-velDir.Z, 0, velDir.X)
							if perp.Magnitude < 0.05 then perp = Vector3.new(1, 0, 0) else perp = perp.Unit end
							return perp
						end
					end
				end
			end
		end
	end
	return nil
end

local function smoothEvade(root, hum, dirVec)
	local flat = Vector3.new(dirVec.X, 0, dirVec.Z)
	if flat.Magnitude < 0.05 then
		flat = -root.CFrame.LookVector
		flat = Vector3.new(flat.X, 0, flat.Z)
	end
	flat = flat.Unit

	local goalPos = root.Position + (flat * 6.5)
	if not isSafePos(goalPos) then return false end

	hum:MoveTo(goalPos)
	local curVel = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(flat.X * 26, math.clamp(curVel.Y, -35, 18), flat.Z * 26)
	return true
end

local function setAntiHit(on)
	syncBtn("antiHit", "Anti-Hit Dodge", on, Color3.fromRGB(235, 115, 35))
	if antiHitConn then antiHitConn:Disconnect() antiHitConn = nil end
	if not on then return end

	antiHitConn = RunService.Heartbeat:Connect(function()
		if not state.antiHit or not isRoundLive() then return end
		if state.huntFling or state.flingAll or state.flyFling or state.flingMurderer or state.flingSheriff or state.headSit or state.orbitPlayer then return end

		local ch = lp.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then return end

		local now = tick()
		if now - lastDodgeTime < 0.16 then return end

		local knifeDir = getThrownKnifeDangerDir(root.Position)
		if knifeDir then
			if smoothEvade(root, hum, knifeDir) then
				lastDodgeTime = now
			end
			return
		end

		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= lp and p.Character and getRole(p) == "Murderer" then
				local mRoot = p.Character:FindFirstChild("HumanoidRootPart")
				local mHum = p.Character:FindFirstChildOfClass("Humanoid")
				if mRoot and mHum and mHum.Health > 0 then
					local delta = root.Position - mRoot.Position
					local dist = delta.Magnitude
					if dist > 0.1 and dist < 14.5 then
						local away = Vector3.new(delta.X, 0, delta.Z)
						if away.Magnitude < 0.05 then
							away = -root.CFrame.LookVector
						else
							away = away.Unit
						end
						local side = Vector3.new(-away.Z, 0, away.X)
						local evadeVec = (away * 0.82 + side * 0.57).Unit
						if smoothEvade(root, hum, evadeVec) then
							lastDodgeTime = now
						end
						break
					end
				end
			end
		end
	end)
end

local function setAntiVoid(on)
	syncBtn("antiVoid", "Anti-Void", on, Color3.fromRGB(35, 175, 130))
	if antiVoidConn then antiVoidConn:Disconnect() antiVoidConn = nil end
	if not on then return end

	antiVoidConn = RunService.Heartbeat:Connect(function()
		if not state.antiVoid then return end
		local ch = lp.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then return end

		if isGroundedSpot(root.Position, ch) and root.Position.Y > -35 then
			lastSafeCF = root.CFrame
		end

		if root.Position.Y < -65 or root.AssemblyLinearVelocity.Y < -115 then
			root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
			root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
			if lastSafeCF and isSafePos(lastSafeCF.Position) then
				root.CFrame = lastSafeCF + Vector3.new(0, 3, 0)
			else
				root.CFrame = CFrame.new(root.Position.X, 25, root.Position.Z)
			end
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
end

local function setSpeed(on)
	syncBtn("speed", "Speed", on, Color3.fromRGB(38, 175, 110))
	if speedConn then speedConn:Disconnect() speedConn = nil end
	local h = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
	if not on then
		if h then h.WalkSpeed = 16 end
		return
	end

	speedConn = RunService.Heartbeat:Connect(function()
		if not state.speed then return end
		local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			local targetSpd = math.clamp(tonumber(state.speedVal) or 32, 1, 300)
			if hum.WalkSpeed ~= targetSpd then
				hum.WalkSpeed = targetSpd
			end
		end
	end)
end

local function removeTpTool()
	local bp = lp:FindFirstChildOfClass("Backpack")
	if bp and bp:FindFirstChild("TP Tool") then
		bp["TP Tool"]:Destroy()
	end
	if lp.Character and lp.Character:FindFirstChild("TP Tool") then
		lp.Character["TP Tool"]:Destroy()
	end
end

local function giveTpTool()
	removeTpTool()
	local bp = lp:FindFirstChildOfClass("Backpack")
	if not bp then return end

	local tool = Instance.new("Tool")
	tool.Name = "TP Tool"
	tool.RequiresHandle = false
	tool.CanBeDropped = false
	tool.ToolTip = "Tap anywhere to Teleport"

	tool.Activated:Connect(function()
		local mouse = lp:GetMouse()
		local hit = mouse and mouse.Hit
		local ch = lp.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if hit and root and hum and hum.Health > 0 then
			local targetPos = hit.Position + Vector3.new(0, 3.2, 0)
			if isSafePos(targetPos) then
				root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
				root.CFrame = CFrame.new(targetPos)
			end
		end
	end)

	tool.Parent = bp
end

local function setTpTool(on)
	syncBtn("tpTool", "TP Tool", on, Color3.fromRGB(235, 145, 30))
	if on then
		giveTpTool()
	else
		removeTpTool()
	end
end

lp.CharacterAdded:Connect(function()
	lastSafeCF = nil
	if state.tpTool then
		task.wait(0.3)
		if state.tpTool then
			giveTpTool()
		end
	end
end)

local function setStableCam(active, pos)
	local cam = workspace.CurrentCamera
	if not cam then return end
	if not active or (pos and not isSafePos(pos)) then
		if camAnchor then
			camAnchor:Destroy()
			camAnchor = nil
		end
		if not state.viewPlayer then
			local h = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
			if h and cam.CameraSubject ~= h then
				cam.CameraSubject = h
			end
		end
		return
	end
	if not camAnchor or not camAnchor.Parent then
		camAnchor = Instance.new("Part")
		camAnchor.Name = "CamLockAnchor"
		camAnchor.Size = Vector3.new(1, 1, 1)
		camAnchor.Transparency = 1
		camAnchor.Anchored = true
		camAnchor.CanCollide = false
		camAnchor.CanQuery = false
		camAnchor.CanTouch = false
		camAnchor.Parent = workspace
	end
	if pos then
		camAnchor.CFrame = CFrame.new(pos)
	end
	if not state.viewPlayer and cam.CameraSubject ~= camAnchor then
		cam.CameraSubject = camAnchor
	end
end

local function cleanPhysics(root)
	if not root then return end
	for _, name in ipairs({"FlingBAV", "FlingThrust", "FlyFlingBAV"}) do
		local obj = root:FindFirstChild(name)
		if obj then obj:Destroy() end
	end
	root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
	root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
	root.RotVelocity = Vector3.new(0, 0, 0)
	root.Velocity = Vector3.new(0, 0, 0)
end

local function getInterceptPos(tRoot, tHum, step)
	local basePos = tRoot.Position
	local vel = tRoot.Velocity
	local moveDir = tHum.MoveDirection
	local spd = math.clamp(tHum.WalkSpeed or 16, 0, 100)
	local lead = (moveDir * (spd * 0.24)) + Vector3.new(
		math.clamp(vel.X * 0.14, -15, 15),
		math.clamp(vel.Y * 0.08, -1.5, 2),
		math.clamp(vel.Z * 0.14, -15, 15)
	)
	local jitter = Vector3.new(math.cos(step * 2.5) * 0.65, -0.35, math.sin(step * 2.5) * 0.65)
	local res = basePos + lead + jitter
	return isSafePos(res) and res or basePos
end

local function findTargetPlayer(query)
	if not query or query == "" then return nil end
	local q = string.lower(string.gsub(query, "%s+", ""))
	if q == "" then return nil end
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp then
			if string.find(string.lower(p.Name), q, 1, true) or string.find(string.lower(p.DisplayName), q, 1, true) then
				return p
			end
		end
	end
	return nil
end

local function clearVisuals()
	for p, h in pairs(highlights) do
		if h then h:Destroy() end
		highlights[p] = nil
	end
	if gunHL then gunHL:Destroy() gunHL = nil end
	if gunBB then gunBB:Destroy() gunBB = nil end
end

local function refreshESP()
	if not state.esp then clearVisuals() return end
	local live = isRoundLive()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp then
			local ch = p.Character
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if not live or not ch or not hum or hum.Health <= 0 then
				if highlights[p] then highlights[p]:Destroy() highlights[p] = nil end
			else
				local col = COLORS[getRole(p)]
				local h = highlights[p]
				if not h or h.Parent ~= ch then
					if h then h:Destroy() end
					h = Instance.new("Highlight")
					h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
					h.FillTransparency = 0.55
					h.OutlineTransparency = 0
					h.Adornee = ch
					h.Parent = ch
					highlights[p] = h
				end
				h.FillColor = col
				h.OutlineColor = col
			end
		end
	end
end

local function grabGun(obj)
	if not state.autoGun or state.grabbing or not obj or not obj.Parent then return end
	local ch = lp.Character
	local root = ch and ch:FindFirstChild("HumanoidRootPart")
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not root or not hum or hum.Health <= 0 or getRole(lp) ~= "Innocent" then return end

	local part = obj:IsA("BasePart") and obj or obj:FindFirstChildWhichIsA("BasePart", true)
	if not part or not isSafePos(part.Position) then return end

	state.grabbing = true
	if typeof(firetouchinterest) == "function" then
		pcall(function()
			firetouchinterest(root, part, 0)
			firetouchinterest(root, part, 1)
		end)
	end

	if obj.Parent and part.Parent and getRole(lp) == "Innocent" then
		if isMurdererNear(part.Position, 12) then
			state.grabbing = false
			return
		end
		local oldCF = root.CFrame
		root.CFrame = part.CFrame
		for _ = 1, 3 do
			RunService.Heartbeat:Wait()
			if not obj.Parent or getRole(lp) ~= "Innocent" then break end
			if root.Parent and part.Parent then root.CFrame = part.CFrame end
		end
		if root.Parent and isSafePos(oldCF.Position) then
			root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
			root.CFrame = oldCF
		end
	end
	state.grabbing = false
end

local function onGun(obj)
	if not obj or not obj.Parent then return end
	if state.autoGun then task.spawn(grabGun, obj) end
	if not state.esp then return end

	if gunHL then gunHL:Destroy() end
	if gunBB th
