local genv = (getgenv and getgenv()) or {}
if genv.NS_AF_Stop then genv.NS_Replacing = true; pcall(genv.NS_AF_Stop); genv.NS_Replacing = nil end
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService  = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local RunService        = game:GetService("RunService")
local CoreGui; pcall(function() CoreGui = game:GetService("CoreGui") end)
local TweenService      = game:GetService("TweenService")
local VirtualUser; pcall(function() VirtualUser = game:GetService("VirtualUser") end)
local LP       = Players.LocalPlayer
local Shared   = ReplicatedStorage:WaitForChild("Shared")
local RemotesF = ReplicatedStorage:WaitForChild("Remotes")
local Config   = Shared:WaitForChild("Config")
local function safeRequire(inst)
if not inst then return nil end
local ok, mod = pcall(require, inst)
return ok and mod or nil
end
local ReelSim      = safeRequire(Shared:WaitForChild("ReelSim", 10))
local CastRules    = safeRequire(Shared:FindFirstChild("CastRules"))
local SpearRules   = safeRequire(Shared:FindFirstChild("SpearRules"))
local FishBookRules= safeRequire(Shared:FindFirstChild("FishBookRules", true))
local FishingCfg   = safeRequire(Config:FindFirstChild("Fishing")) or {}
local BucketCfg    = safeRequire(Config:FindFirstChild("FishBucket")) or {}
local OrchardCfg   = safeRequire(Config:FindFirstChild("Orchard")) or {}
local RubberCfg    = safeRequire(Config:FindFirstChild("RubberJob")) or {}
local SpearCfg     = safeRequire(Config:FindFirstChild("Spearfishing"))
local GardenCfg    = safeRequire(Config:FindFirstChild("Garden")) or {}
local CHARGE_TIME  = tonumber(FishingCfg.CHARGE_TIME) or 1.2
local BUCKET_TOOL  = BucketCfg.TOOL_NAME
local ORCH_TYPES   = OrchardCfg.Types or {}
local RUBBER_T     = ORCH_TYPES.Rubber or {}
local CUP_PART     = (RUBBER_T.cup and RUBBER_T.cup.part) or "LatexCup"
local CUP_CENTER   = (RUBBER_T.cup and RUBBER_T.cup.center) or Vector3.new(-0.3102, 1.99, 1.0934)
local TAP          = RubberCfg.TAP or { hold = 2.5, reach = 6, rest = 480, spot = Vector3.new(-0.32557, 3.10476, 0.56482) }
local MINI         = RubberCfg.MINI or { uFrom = 0.15, uTo = 0.425, maxSpeed = 0.6, band = 0.14 }
local TRACE_STEPS  = (RubberCfg.TRACE and RubberCfg.TRACE.STEPS) or 20
local BUYER        = OrchardCfg.Buyer or { fallback = Vector3.new(-670, 12, 1272), promptAt = Vector3.new(12, -0.6, -1.5),
path = { "Map", "Island", "BuyerIslet", "Buyer_RubberDurian" } }
local GARDEN_PLANTS = {}
do
local src = GardenCfg.Plants or GardenCfg.PLANTS or GardenCfg
if type(src) == "table" then
for id, v in pairs(src) do
if type(id) == "string" and type(v) == "table" and (v.seed or v.sell or v.first) then table.insert(GARDEN_PLANTS, id) end
end
end
table.sort(GARDEN_PLANTS)
if #GARDEN_PLANTS == 0 then
GARDEN_PLANTS = { "SpringOnion", "MorningGlory", "BirdChili", "HolyBasil", "Galangal", "ThaiEggplant", "Turmeric", "PeaEggplant" }
end
end
local Alive, Conns, Threads = true, {}, {}
local Cfg = {
AutoFish = false, AutoCrab = false, AutoOrchard = false, AutoLatex = false, AutoRubber = false, AutoSpear = false,
AutoSea = false, AutoDurian = false,
AutoBucket = true, AutoSell = false, SellEvery = 0, KeepIllegal = false, ReleaseBig = false, Power = 1.0,
CrabMinItems = 2, CrabRebait = true, CrabBuyBait = true, CrabSellPct = 80,
OrchDurian = false, OrchPalm = true, OrchSator = true, OrchCoconut = false, OrchPreferDropped = true,
AutoGarden = false, GardenBuySeed = true, GardenSeedIdx = 1, GardenSell = true,
AutoCageFeed = false, CageBuyFeed = true,
AutoUpgradeRaft = false, AutoClaims = false, AutoRebirth = false,
AutoHopEmpty = false, AntiAFK = true,
AutoHopCrowd = false, HopAt = 6, HopReexec = true,
TravelSpeed = 70,
}
local MAIN_MODES = { "AutoFish", "AutoCrab", "AutoOrchard", "AutoLatex", "AutoRubber", "AutoSpear", "AutoSea", "AutoDurian" }
Cfg.UseGates, Cfg.AvoidOwner, Cfg.OwnerAvoid = true, true, 150
Cfg.OrchNightOnly = false
Cfg.AutoGreatKeep = true
Cfg.FishMinPrice, Cfg.FishKeepRare = 0, true
local Stats = { caught = 0, lost = 0, sold = 0, sinceSell = 0, taps = 0, fruit = 0, latex = 0,
crabPulls = 0, spear = 0, harvest = 0, fed = 0, claims = 0, rebirth = 0, upgrades = 0, great = 0, rods = 0 }
local CurCast, Charging, Tapping, Cutting, Pulling = nil, false, false, false, nil
local BiteFor, EndFor = {}, {}
local setStatus = function() end
local paintToggles = function() end
local statusText = "พร้อม"
local function track(c) table.insert(Conns, c); return c end
local function sleep(t)
local e = os.clock() + (t or 0)
repeat task.wait() until not Alive or os.clock() >= e
return Alive
end
local function R(name) return RemotesF:FindFirstChild(name) or RemotesF:WaitForChild(name, 5) end
local function call(remote, ...)
if type(remote) == "string" then remote = R(remote) end
if not remote then return nil end
local args = table.pack(...)
for _ = 1, 3 do
local ok, res = pcall(function() return remote:InvokeServer(table.unpack(args, 1, args.n)) end)
if not ok then return nil end
if not (type(res) == "table" and type(res.key) == "string" and res.key:sub(-8) == "TOO_FAST") then return res end
task.wait(0.35)
end
return nil
end
local function okRes(r) return type(r) == "table" and r.ok == true end
Cfg._enc = function(v)
local Http = game:GetService("HttpService")
local ok, j = pcall(function() return Http:JSONEncode(v) end)
if ok then return j end
local function clean(x, d)
if type(x) == "string" then
for _ = 1, 8 do
local n, bad = utf8.len(x)
if n then return x end
x = x:sub(1, bad - 1)
end
return ""
elseif type(x) == "table" and d < 5 then
local o = {}
for k, y in pairs(x) do o[k] = clean(y, d + 1) end
return o
elseif type(x) == "number" or type(x) == "boolean" then return x end
return tostring(x)
end
ok, j = pcall(function() return Http:JSONEncode(clean(v, 0)) end)
return ok and j or nil
end
local function dbg(tag, v)
if Cfg._evAdd then pcall(Cfg._evAdd, tostring(tag), v) end
if not appendfile then return end
local s
if type(v) == "table" then
s = Cfg._enc(v) or ("<table " .. tostring(v) .. ">")
else
s = tostring(v)
end
if #s > 900 then s = s:sub(1, 900) .. "…" end
pcall(appendfile, "shawtyX_log.txt", os.date("%H:%M:%S") .. "  [dbg] " .. tag .. ": " .. s .. "\n")
end
local function keyOf(r) return type(r) == "table" and tostring(r.key) or "?" end
local function char() return LP.Character end
local function hrp() local c = char(); return c and c:FindFirstChild("HumanoidRootPart") end
local function hum() local c = char(); return c and c:FindFirstChildOfClass("Humanoid") end
local function money() return tonumber(LP:GetAttribute("Money")) or 0 end
Cfg.MoveMode  = 4
Cfg.RunSpeed  = 45
Cfg.AntiDrown = true
local PathfindingService = game:GetService("PathfindingService")
local lastTravelEnd, hoverPos, traveling = 0, nil, false
local LastSafeCF, origWalkSpeed = nil, nil
local waterParams = RaycastParams.new()
waterParams.FilterType = Enum.RaycastFilterType.Exclude
waterParams.IgnoreWater = false
track(RunService.Heartbeat:Connect(function()
if hoverPos then
local r = hrp()
if r then
r.AssemblyLinearVelocity = Vector3.zero
r.CFrame = CFrame.new(hoverPos) * (r.CFrame - r.CFrame.Position)
end
end
end))
local function stopHover() hoverPos = nil end
Cfg.Ghost, Cfg.GhostWalk = false, true
local walkingNow = false
local AbortMove = false
local ghostSaved = {}
local function ghostActive() if Cfg._onBoat then return Cfg._ghostNow == true end return Cfg.Ghost or (Cfg.GhostWalk and (traveling or walkingNow)) end
local function restoreGhost()
for p in pairs(ghostSaved) do
if p.Parent then pcall(function() p.CanCollide = true end) end
end
table.clear(ghostSaved)
end
track(RunService.Stepped:Connect(function()
local c = char(); if not c then return end
if ghostActive() then
for _, p in ipairs(c:GetDescendants()) do
if p:IsA("BasePart") and p.CanCollide then
ghostSaved[p] = true
p.CanCollide = false
end
end
elseif next(ghostSaved) then
restoreGhost()
end
end))
local function isWaterBelow(pos)
waterParams.FilterDescendantsInstances = { char() }
local hit = workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -25, 0), waterParams)
return hit ~= nil and hit.Material == Enum.Material.Water
end
Cfg.HopDist  = 25
Cfg.HopDelay = 0.35
local HOP_RISE = 10
local pulledBack = 0
local surfParams = RaycastParams.new()
surfParams.FilterType = Enum.RaycastFilterType.Exclude
surfParams.IgnoreWater = false
surfParams.RespectCanCollide = true
local function surfaceY(x, z, fromY)
surfParams.FilterDescendantsInstances = { char(), workspace:FindFirstChild("OrchardFruit"), workspace:FindFirstChild("OrchardDropped"),
workspace:FindFirstChild("CrabTraps") }
local hit = workspace:Raycast(Vector3.new(x, fromY + 60, z), Vector3.new(0, -260, 0), surfParams)
return hit and hit.Position.Y or nil
end
local function teleportTo(goal)
local r = hrp(); if not r then return false end
local h = hum()
if h and h.SeatPart then h.Sit = false; task.wait(0.2) end
local wasTraveling = traveling
traveling = true
local hop = math.clamp(Cfg.HopDist * (Cfg._slowF or 1), 10, 60)
local okAll = false
for _ = 1, 4 do
local pulled = false
local best = (goal - r.Position).Magnitude
local noProgress = 0
local tEnd = os.clock() + math.max(25, best / 4)
while Alive do
r = hrp(); if not r then hoverPos = nil; traveling = wasTraveling; return false end
local cur = r.Position
local delta = goal - cur
if delta.Magnitude < 1 then break end
local flat = Vector3.new(delta.X, 0, delta.Z)
local fstep = flat.Magnitude > 0.01 and flat.Unit * math.min(flat.Magnitude, hop) or Vector3.zero
local nextPos
if flat.Magnitude <= hop + 0.5 then
nextPos = Vector3.new(goal.X, cur.Y + math.clamp(delta.Y, -45, HOP_RISE), goal.Z)
else
local nx, nz = cur.X + fstep.X, cur.Z + fstep.Z
local sy = surfaceY(nx, nz, math.max(cur.Y, goal.Y))
local ty = sy and (sy + 3) or cur.Y
nextPos = Vector3.new(nx, cur.Y + math.clamp(ty - cur.Y, -45, HOP_RISE), nz)
end
local look = flat.Magnitude > 0.1 and flat.Unit or (r.CFrame.LookVector * Vector3.new(1, 0, 1))
if look.Magnitude < 0.1 then look = Vector3.new(0, 0, -1) end
r.AssemblyLinearVelocity = Vector3.zero
r.CFrame = CFrame.lookAt(nextPos, nextPos + look)
hoverPos = nextPos
if not sleep(math.max(Cfg.HopDelay + (Cfg._slowD or 0), 0.26)) then break end
r = hrp()
if r and (r.Position - nextPos).Magnitude > 15 then pulled = true; break end
local dnow = r and (goal - r.Position).Magnitude or best
if dnow < best - 2 then best = dnow; noProgress = 0 else noProgress += 1 end
if noProgress >= 5 or os.clock() > tEnd then pulled = true; break end
end
hoverPos = nil
if not pulled then
r = hrp()
okAll = r ~= nil and (r.Position - goal).Magnitude < 8
if okAll then break end
end
pulledBack += 1
hop = math.max(12, hop * 0.5)
setStatus(("โดนดึงกลับ ลองใหม่ด้วยช่วง %d studs (รวม %d ครั้ง)"):format(math.floor(hop), pulledBack))
sleep(1.7)
end
traveling = wasTraveling
return okAll
end
local function smoothTo(goal)
local r = hrp(); if not r then return false end
local cur = r.Position
local tEnd = os.clock() + math.max(20, (goal - cur).Magnitude / math.max(Cfg.TravelSpeed or 70, 10) * 2 + 5)
while Alive do
r = hrp(); if not r then return false end
if (r.Position - cur).Magnitude > 15 then
pulledBack += 1
setStatus(("บินแล้วโดนดึงกลับ (รวม %d ครั้ง)"):format(pulledBack))
return false
end
if os.clock() > tEnd then return false end
local delta = goal - cur
local d = delta.Magnitude
if d < 0.5 then break end
local dt = task.wait()
cur = cur + delta.Unit * math.min(d, Cfg.TravelSpeed * (Cfg._slowF or 1) * dt)
r.AssemblyLinearVelocity = Vector3.zero
local flat = Vector3.new(delta.X, 0, delta.Z)
r.CFrame = flat.Magnitude > 0.1 and CFrame.lookAt(cur, cur + flat) or CFrame.new(cur)
end
return Alive
end
local function walkTo(pos, timeout)
local h, r = hum(), hrp()
if not (h and r) then return false end
walkingNow = true
local t0, lastPos, lastMove = os.clock(), r.Position, os.clock()
h:MoveTo(pos)
local ok = false
while Alive and os.clock() - t0 < (timeout or 20) do
r = hrp(); if not r then break end
if AbortMove then h:MoveTo(r.Position); break end
if (Vector3.new(r.Position.X, 0, r.Position.Z) - Vector3.new(pos.X, 0, pos.Z)).Magnitude < 2.5 then ok = true; break end
if (r.Position - lastPos).Magnitude > 1 then lastPos, lastMove = r.Position, os.clock()
elseif os.clock() - lastMove > 1.2 then h.Jump = true; lastMove = os.clock() end
h:MoveTo(pos)
task.wait(0.15)
end
walkingNow = false
return ok
end
local function stopWalking()
local h, r = hum(), hrp()
if h and r then h:MoveTo(r.Position) end
end
local function setRunSpeed(on)
local h = hum(); if not h then return end
if on then
if not origWalkSpeed then origWalkSpeed = h.WalkSpeed end
h.WalkSpeed = Cfg.RunSpeed
elseif origWalkSpeed then
h.WalkSpeed = origWalkSpeed
origWalkSpeed = nil
end
end
Cfg.RunFallbackTp = false
local RUN_LEG = 220
local function isSwimming(h) return h and h:GetState() == Enum.HumanoidStateType.Swimming end
local function followPath(h, from, to)
local path = PathfindingService:CreatePath({
AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, AgentCanClimb = true, WaypointSpacing = 8,
Costs = { Water = math.huge },
})
local computed = pcall(function() path:ComputeAsync(from, to) end)
if not (computed and path.Status == Enum.PathStatus.Success) then return "nopath" end
for _, wp in ipairs(path:GetWaypoints()) do
if not Alive then return "dead" end
if wp.Action == Enum.PathWaypointAction.Jump then h.Jump = true end
h:MoveTo(wp.Position)
local t0, lastP, lastT = os.clock(), nil, os.clock()
while Alive do
local r = hrp(); if not r or h.Health <= 0 then return "dead" end
if AbortMove or (Cfg._walkMode and Cfg.MoveMode ~= Cfg._walkMode) then h:MoveTo(r.Position); return "abort" end
if isSwimming(h) then return "water" end
if (Vector3.new(r.Position.X, 0, r.Position.Z) - Vector3.new(wp.Position.X, 0, wp.Position.Z)).Magnitude < 3 then break end
if lastP and (r.Position - lastP).Magnitude > 0.5 then lastT = os.clock() end
lastP = r.Position
if os.clock() - lastT > 1.2 then h.Jump = true; lastT = os.clock() end
if os.clock() - t0 > 4 then return "stuck" end
task.wait(0.05)
end
end
return "ok"
end
local function runTo(goal)
local h, r = hum(), hrp()
if not (h and r) then return false end
local fallback = function(why)
setRunSpeed(false)
if Cfg.RunFallbackTp then
setStatus("เดินไปไม่ได้ (" .. why .. ") ใช้วาร์ปทีละช่วงแทน")
return teleportTo(goal)
end
setStatus("เดินไปไม่ได้ (" .. why .. ")")
return false
end
if isWaterBelow(goal) then return fallback("ปลายทางเป็นน้ำ") end
if isSwimming(h) and LastSafeCF then teleportTo(LastSafeCF.Position + Vector3.new(0, 2, 0)) end
setRunSpeed(true)
local fails = 0
for _ = 1, 40 do
if not Alive then break end
h, r = hum(), hrp()
if not (h and r) then setRunSpeed(false); return false end
local flat = Vector3.new(goal.X - r.Position.X, 0, goal.Z - r.Position.Z)
if flat.Magnitude < 5 and math.abs(goal.Y - r.Position.Y) < 8 then setRunSpeed(false); return true end
local legEnd = goal
if flat.Magnitude > RUN_LEG then
local p = r.Position + flat.Unit * RUN_LEG
local sy = surfaceY(p.X, p.Z, math.max(r.Position.Y, goal.Y))
legEnd = Vector3.new(p.X, (sy or r.Position.Y) + 3, p.Z)
if isWaterBelow(legEnd) then legEnd = goal end
end
local res = followPath(h, r.Position, legEnd)
if res == "dead" or res == "abort" then setRunSpeed(false); return false end
if res == "water" then
stopWalking()
if LastSafeCF then teleportTo(LastSafeCF.Position + Vector3.new(0, 2, 0)) end
return fallback("ทางผ่านน้ำ")
end
if res ~= "ok" then
fails += 1
if fails >= 2 then return fallback(res == "nopath" and "หาทางไม่เจอ" or "ติด") end
h.Jump = true
task.wait(0.3)
else
fails = 0
end
end
setRunSpeed(false)
r = hrp()
if r and (r.Position - goal).Magnitude < 8 then return true end
return fallback("ไกลเกินไป")
end
local OwnersCfg = safeRequire(Config:FindFirstChild("OrchardOwners")) or {}
local SITES = {}
for _, s in pairs(OwnersCfg.Sites or {}) do
if type(s) == "table" and type(s.fence) == "table" then
if type(s.gates) ~= "table" then s.gates = {} end
table.insert(SITES, s)
end
end
local function siteAt(p)
for _, s in ipairs(SITES) do
local f = s.fence
if p.X >= f.minX and p.X <= f.maxX and p.Z >= f.minZ and p.Z <= f.maxZ then return s end
end
return nil
end
local function groundPoint(x, z, refY)
local sy = surfaceY(x, z, refY or 30)
return Vector3.new(x, (sy or refY or 8) + 3, z)
end
local function gatePoints(s, g)
local f = s.fence
local gx, gz = g.pos.X, g.pos.Y
local d = { math.abs(gz - f.minZ), math.abs(gz - f.maxZ), math.abs(gx - f.minX), math.abs(gx - f.maxX) }
local normals = { Vector3.new(0, 0, -1), Vector3.new(0, 0, 1), Vector3.new(-1, 0, 0), Vector3.new(1, 0, 0) }
local bi = 1
for i = 2, 4 do if d[i] < d[bi] then bi = i end end
local n = normals[bi]
local base = Vector3.new(gx, 0, gz)
local o, i = base + n * 10, base - n * 10
for _, other in ipairs(SITES) do
if other ~= s then
local f2 = other.fence
if o.X >= f2.minX and o.X <= f2.maxX and o.Z >= f2.minZ and o.Z <= f2.maxZ then return nil, nil end
end
end
return groundPoint(i.X, i.Z), groundPoint(o.X, o.Z)
end
local function flatDist(a, b) return (Vector3.new(a.X, 0, a.Z) - Vector3.new(b.X, 0, b.Z)).Magnitude end
local function routeTo(from, goal)
local pts = {}
if Cfg.UseGates and #SITES > 0 then
local a, b = siteAt(from), siteAt(goal)
if a and a ~= b then
local best, bi, bo
for _, g in ipairs(a.gates) do
local ins, out = gatePoints(a, g)
if ins and out then
local c = flatDist(from, ins) + flatDist(out, goal)
if not best or c < best then best, bi, bo = c, ins, out end
end
end
if bi then
table.insert(pts, bi); table.insert(pts, bo)
from = bo
end
end
if b and b ~= a then
local best, bi, bo
for _, g in ipairs(b.gates) do
local ins, out = gatePoints(b, g)
if ins and out then
local c = flatDist(from, out) + flatDist(ins, goal)
if not best or c < best then best, bi, bo = c, ins, out end
end
end
if bi then table.insert(pts, bo); table.insert(pts, bi) end
end
end
table.insert(pts, goal)
return pts
end
local function moveLockReason()
for k, v in pairs(LP:GetAttributes()) do
if v and type(k) == "string" and (k:sub(1, 14) == "Move_LockMove_" or k:sub(1, 10) == "Move_Lock_") then return k end
end
local h = hum()
if h and h.WalkSpeed < 1 then return "WalkSpeed=0" end
return nil
end
local function rotY(v, deg)
local a = math.rad(deg)
local c, s = math.cos(a), math.sin(a)
return Vector3.new(v.X * c - v.Z * s, 0, v.X * s + v.Z * c)
end
local function walkPath(goal)
setRunSpeed(false)
do
local h0 = hum()
if h0 then h0:UnequipTools() end
end
local fails = 0
for _ = 1, 80 do
if not Alive then return false end
local h, r = hum(), hrp()
if not (h and r) or h.Health <= 0 then return false end
local flat = Vector3.new(goal.X - r.Position.X, 0, goal.Z - r.Position.Z)
if flat.Magnitude < 3.5 and math.abs(goal.Y - r.Position.Y) < 10 then return true end
local lock = moveLockReason()
if lock then
setStatus("ตัวละครถูกล็อกการเดิน (" .. lock .. ") รอ...")
local t0 = os.clock()
while Alive and moveLockReason() and os.clock() - t0 < 8 do task.wait(0.3) end
if moveLockReason() then return false end
end
setStatus(("กำลังเดิน... เหลือ %d studs"):format(math.floor(flat.Magnitude)))
local legEnd = goal
local res = followPath(h, r.Position, goal)
if res == "nopath" and AbortMove then res = "abort" end
if res == "nopath" and (Cfg.Ghost or Cfg.GhostWalk) then
local dist = flat.Magnitude
local wet = false
local steps = math.max(1, math.floor(dist / 12))
for i = 1, steps do
local p = r.Position + flat.Unit * (dist * i / steps)
local sy = surfaceY(p.X, p.Z, math.max(r.Position.Y, goal.Y))
if not sy or isWaterBelow(Vector3.new(p.X, sy + 3, p.Z)) then wet = true; break end
end
if not wet then
setStatus(("ทะลุสิ่งกีดขวาง เดินตรงไป %d studs"):format(math.floor(dist)))
if walkTo(goal, math.min(90, dist / 12 + 6)) then return true end
if AbortMove then return false end
local r2 = hrp()
if r2 and flatDist(r2.Position, r.Position) > 8 then res = "ok" end
end
end
if res == "nopath" then
local dir = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(0, 0, -1)
local moved, tStart = false, os.clock()
for _, d in ipairs({ 130, 60, 25 }) do
if d < flat.Magnitude then
for _, ang in ipairs({ 0, 30, -30, 65, -65, 110, -110 }) do
if AbortMove then res = "abort"; break end
if os.clock() - tStart > 4 then break end
local p = r.Position + rotY(dir, ang) * d
local sy = surfaceY(p.X, p.Z, math.max(r.Position.Y, goal.Y))
if sy then
local cand = Vector3.new(p.X, sy + 3, p.Z)
if not isWaterBelow(cand) then
local res2 = followPath(h, r.Position, cand)
if res2 == "ok" then moved = true; legEnd = cand; break end
if res2 == "water" or res2 == "dead" or res2 == "abort" then res = res2; break end
end
end
end
end
if moved or res ~= "nopath" or os.clock() - tStart > 4 then break end
end
if moved then res = "ok" end
end
if res == "dead" or res == "abort" then return false end
if res == "water" then
if LastSafeCF then
h:MoveTo(LastSafeCF.Position)
local t0 = os.clock()
while Alive and isSwimming(h) and os.clock() - t0 < 10 do task.wait(0.2) end
end
setStatus("เดินไปไม่ถึง (ทางผ่านน้ำ)")
return false
end
if res == "ok" then
fails = 0
r = hrp()
if r and legEnd == goal and (Vector3.new(goal.X - r.Position.X, 0, goal.Z - r.Position.Z)).Magnitude < 12 then
walkTo(goal, 4)
r = hrp()
return r ~= nil and (Vector3.new(goal.X - r.Position.X, 0, goal.Z - r.Position.Z)).Magnitude < 5
end
else
fails += 1
if fails >= 3 then
setStatus("เดินไปไม่ถึง (" .. (res == "nopath" and "หาทางไม่เจอ" or "ติด") .. ")")
return false
end
if res == "stuck" then h.Jump = true end
task.wait(0.4)
end
end
return false
end
local function returnTo(pos)
if Cfg.MoveMode == 4 or Cfg.MoveMode == 2 then
local h = hum()
if h then h:MoveTo(pos) end
return true
end
return teleportTo(pos + Vector3.new(0, 2, 0))
end
local function travelTo(goal, keepHover)
if typeof(goal) == "CFrame" then goal = goal.Position end
local r = hrp(); if not r then return false end
local dist = (goal - r.Position).Magnitude
hoverPos = nil
if Cfg.MoveMode == 4 and keepHover then
setStatus("เดินปกติไปกลางน้ำไม่ได้ (ไซปู/ฉมวกต้องใช้โหมดอื่น)")
return false
end
traveling = true
Cfg._moveBusy = true
local ok = true
local pts = routeTo(r.Position, goal)
for i, p in ipairs(pts) do
if not Alive then break end
local last = (i == #pts)
local legOk
for _ = 1, 6 do
local mode = Cfg.MoveMode
Cfg._walkMode = mode
if Cfg.MoveMode == 4 then legOk = walkPath(p)
elseif Cfg.MoveMode == 2 and not (keepHover and last) then
Cfg._boost = true
legOk = walkPath(p)
Cfg._boost = false
elseif Cfg.MoveMode == 3 then legOk = smoothTo(p)
else legOk = teleportTo(p) end
Cfg._walkMode = nil
if legOk or not Alive or AbortMove or Cfg.MoveMode == mode then break end
end
if not legOk then ok = false; break end
end
traveling = false
Cfg._moveBusy = false
if not Alive then return false end
r = hrp()
local reached = ok and r ~= nil and (r.Position - goal).Magnitude < 8
if keepHover and reached then hoverPos = goal end
if dist > 25 then lastTravelEnd = os.clock() end
return reached
end
local function slowDown()
Cfg._slowF = math.max(0.3, (Cfg._slowF or 1) * 0.6)
Cfg._slowD = math.min(0.45, (Cfg._slowD or 0) + 0.1)
end
local function arrive(goal, keepHover)
if typeof(goal) == "CFrame" then goal = goal.Position end
if Cfg.MoveMode == 4 or (Cfg.MoveMode == 2 and not keepHover) then return travelTo(goal, keepHover) end
Cfg._moveBusy = true
for attempt = 1, 3 do
if not travelTo(goal, keepHover) then Cfg._moveBusy = false; return false end
Cfg._moveBusy = true
local pulled = false
local watchEnd = os.clock() + math.max(3.2 - (os.clock() - lastTravelEnd), 0)
while Alive and os.clock() < watchEnd do
local r = hrp(); if not r then Cfg._moveBusy = false; return false end
if (r.Position - goal).Magnitude > 15 then pulled = true; break end
task.wait(0.1)
end
if not Alive then Cfg._moveBusy = false; return false end
if not pulled then
Cfg._slowF, Cfg._slowD = 1, 0
Cfg._moveBusy = false
return true
end
stopHover()
slowDown()
setStatus(("ถึงแล้วโดนดึงกลับ ลดความเร็ว → ช่วง %d studs / %.2fs (ลองรอบ %d)"):format(
math.floor(math.clamp(Cfg.HopDist * Cfg._slowF, 10, 60)), Cfg.HopDelay + Cfg._slowD, attempt + 1))
sleep(2)
end
Cfg._moveBusy = false
return false
end
local function goSafe()
stopHover()
local h = hum()
local wet = h and (h:GetState() == Enum.HumanoidStateType.Swimming or h.FloorMaterial == Enum.Material.Air)
if LastSafeCF and wet then
Cfg._moveBusy = true
returnTo(LastSafeCF.Position)
Cfg._moveBusy = false
end
end
table.insert(Threads, task.spawn(function()
while Alive do
local h, r = hum(), hrp()
if h and r and h.Health > 0 then
local st = h:GetState()
local onGround = h.FloorMaterial ~= Enum.Material.Air and h.FloorMaterial ~= Enum.Material.Water
if not hoverPos and not traveling and onGround and st ~= Enum.HumanoidStateType.Swimming then
LastSafeCF = r.CFrame
elseif Cfg.AntiDrown and not hoverPos and not traveling and not Cfg._moveBusy and not Cfg._onBoat
and st == Enum.HumanoidStateType.Swimming and LastSafeCF then
Cfg._moveBusy = true
returnTo(LastSafeCF.Position)
Cfg._moveBusy = false
end
end
task.wait(0.5)
end
end))
track(RunService.Heartbeat:Connect(function(dt)
if not (Cfg._boost and Cfg.MoveMode == 2) then return end
local h, r = hum(), hrp()
if not (h and r) or h.Health <= 0 then return end
local md = h.MoveDirection
if md.Magnitude < 0.1 then return end
if h.FloorMaterial == Enum.Material.Air or h.FloorMaterial == Enum.Material.Water then return end
if h:GetState() == Enum.HumanoidStateType.Swimming then return end
local extra = math.clamp((Cfg.RunSpeed or 45) - h.WalkSpeed, 0, 84)
if extra <= 0 then return end
local flat = Vector3.new(md.X, 0, md.Z)
if flat.Magnitude < 0.1 then return end
local step = flat.Unit * extra * math.min(dt, 0.05)
if isWaterBelow(r.Position + step * 4) then return end
r.CFrame = r.CFrame + step
end))
table.insert(Threads, task.spawn(function()
if not (isfile and readfile and writefile) then return end
while Alive do
task.wait(1.5)
local okF, has = pcall(isfile, "shawtyX_cmd.txt")
if okF and has then
local okR, cmd = pcall(readfile, "shawtyX_cmd.txt")
pcall(function() if delfile then delfile("shawtyX_cmd.txt") else writefile("shawtyX_cmd.txt", "") end end)
if okR and type(cmd) == "string" and cmd:match("%S") then
local w = {}
for t in cmd:gmatch("%S+") do table.insert(w, t) end
local r = hrp()
if w[1] == "where" and r then
dbg("where", { x = math.floor(r.Position.X), y = math.floor(r.Position.Y), z = math.floor(r.Position.Z), mode = Cfg.MoveMode })
elseif w[1] == "ai" and Cfg._AI then
local l = Cfg._AI.scan(w[2])
local o = {}
for i, f in ipairs(l) do o[i] = f.sev .. ":" .. f.id end
dbg("ai scan", { topic = w[2] or "all", found = o, uiErr = Cfg._aiErr, ui = Cfg._AI.show ~= nil })
if Cfg._AI.show then Cfg._AI.show(true) end
if writefile then pcall(writefile, "shawtyX_report.txt", Cfg._AI.report()) end
elseif w[1] == "ask" and Cfg._AI and Cfg._AI.ask then
Cfg._AI.show(true); Cfg._AI.ask(cmd:sub(5))
elseif w[1] == "kicktest" then
dbg("kicktest", tostring(Cfg.AutoSea)); LP:Kick("shawtyX test")
elseif w[1] == "resettest" then
local h = hum()
Cfg._hopQuiet = os.clock() + 900
if h then dbg("resettest", { mode = Cfg.MoveMode }); h.Health = 0 end
elseif w[1] == "asktest" and Cfg._AI and Cfg._AI.reply then
local o = {}
for q in readfile("shawtyX_ai_q.txt"):gmatch("[^\r\n]+") do
local ok, r = pcall(Cfg._AI.reply, q)
local m = {}
if ok then for _, d in ipairs(r.more or {}) do table.insert(m, d.title) end end
table.insert(o, "### " .. q .. "\n" .. (ok and ("[" .. tostring(r.kind) .. "|" .. tostring(r.id or r.topic) .. "|" .. tostring(r.score) .. "] " .. tostring(r.text) .. (#m > 0 and "\n  more: " .. table.concat(m, " / ") or "")) or "ERROR " .. tostring(r)))
end
if w[2] == "docs" then for _, d in ipairs(Cfg._AI.KB.docs()) do table.insert(o, "=== " .. d.kind .. " " .. tostring(d.id) .. " | " .. d.title .. "\n" .. (d.kind == "game" and d.body or "")) end end
writefile("shawtyX_ai_a.txt", table.concat(o, "\n"))
dbg("asktest", { n = #o })
elseif w[1] == "set" and w[3] and Cfg[w[2]] ~= nil then
local v = w[3]
if v == "true" or v == "false" then v = v == "true" else v = tonumber(v) end
if type(v) == type(Cfg[w[2]]) then Cfg[w[2]] = v; paintToggles(); dbg("set", w[2] .. "=" .. tostring(v)) end
elseif w[1] == "mode" and tonumber(w[2]) then
Cfg.MoveMode = tonumber(w[2]); paintToggles()
dbg("mode", Cfg.MoveMode)
elseif w[1] == "boatdiag" and Cfg._VH then
if w[2] then Cfg._hopQuiet = os.clock() + 1200 end
local V = Cfg._VH
local b = V.myBoat()
local o = { me = r and tostring(r.Position), tow = LP:GetAttribute("TowState"), lp = {} }
for k, v in pairs(LP:GetAttributes()) do if k:find("Boat") or k:find("Tow") or k:find("Call") or k:find("Move") or k:find("Shield") or k:find("Pin") or k:find("Lock") then o.lp[k] = tostring(v) end end
if b then
local pp, seat = b.PrimaryPart, V.seatOf(b)
o.boat, o.seat, o.vel, o.anch = tostring(pp.Position), seat and tostring(seat.Position), tostring(pp.AssemblyLinearVelocity), pp.Anchored
o.age = pp.ReceiveAge
if isnetworkowner then pcall(function() o.own, o.ownMe = isnetworkowner(pp), r and isnetworkowner(r) end) end
o.meAge = r and r.ReceiveAge
o.battr = {}
for k, v in pairs(b:GetAttributes()) do o.battr[k] = tostring(v) end
end
dbg("boatdiag", "\n" .. tostring(Cfg._enc(o)):sub(1, 850))
if Cfg._enc and writefile then writefile("shawtyX_boatdiag.txt", tostring(Cfg._enc(o))) end
elseif w[1] == "fueltest" and Cfg._VH then
Cfg._hopQuiet = os.clock() + 900
Cfg._VH.fuelTest = true
Cfg._VH.pressWay = tonumber(w[2]) or Cfg._VH.pressWay
local b = Cfg._VH.myBoat()
dbg("fueltest", { sea = Cfg.AutoSea, boat = b ~= nil, fuel = b and math.floor(Cfg._VH.fuelShare(b) * 100), lv = b and b:GetAttribute("BoatLevel") })
elseif w[1] == "hop" then
if Cfg._serverHop then task.spawn(Cfg._serverHop, "manual") end
elseif w[1] == "hoplist" then
local web, wk = Cfg._webRows()
local gm, gk = Cfg._gameRows()
local function low(l) table.sort(l, function(x, y) return x.n < y.n end); local o = {}; for i = 1, math.min(12, #l) do o[i] = l[i].n end; return o end
local g, hw, hg = {}, nil, nil
for _, x in ipairs(gm) do g[x.job or ""] = x.n; if x.here or x.job == game.JobId then hg = x.n end end
local pair = {}
for i, x in ipairs(web) do if x.here then hw = x.n end; if i <= 12 then pair[i] = x.n .. ">" .. tostring(g[x.job]) end end
Cfg._hopLog("hoplist", { actual = #Players:GetPlayers(), hereWeb = hw, hereGame = hg, web = low(web), webKey = wk, game = low(gm), gameKey = gk, webVsGame = pair })
elseif w[1] == "rods" and Cfg._RodLib then
local RL = Cfg._RodLib
local l, ids = RL.list(), {}
for _, x in ipairs(l) do table.insert(ids, x.id .. ":" .. tostring(x.tier) .. ":" .. x.tool.Name) end
local p = RL.pick()
dbg("rods", { own = ids, choice = Cfg.RodChoice, using = p and p.id or "none" })
elseif w[1] == "travel" and r then
local mode = tonumber(w[2]) or Cfg.MoveMode
local goal = Vector3.new(tonumber(w[3]) or 0, tonumber(w[4]) or 0, tonumber(w[5]) or 0)
if w[6] == "g" then goal = groundPoint(goal.X, goal.Z, math.max(goal.Y, r.Position.Y) + 30) end
local oldMode = Cfg.MoveMode
Cfg.MoveMode = mode
local pb0 = pulledBack
local jumps, maxJump = 0, 0
local last = r.Position
local t0 = os.clock()
local done = false
task.spawn(function()
while Alive and not done do
task.wait(0.1)
local rr = hrp()
if rr then
local d = (rr.Position - last).Magnitude
if d > maxJump then maxJump = d end
if mode ~= 1 and d > 20 then jumps += 1 end
last = rr.Position
end
end
end)
local ok = arrive(goal)
sleep(3.5)
done = true
local rr = hrp()
dbg("travel", { mode = mode, ok = ok, secs = math.floor((os.clock() - t0) * 10) / 10,
dist_left = rr and math.floor((rr.Position - goal).Magnitude) or -1,
hop_pulls = pulledBack - pb0, walk_pulls = jumps, max_jump = math.floor(maxJump) })
Cfg.MoveMode = oldMode
end
end
end
end
end))
local function findTool(pred)
for _, cont in ipairs({ char(), LP:FindFirstChild("Backpack") }) do
if cont then
for _, t in ipairs(cont:GetChildren()) do
if t:IsA("Tool") and pred(t) then return t, cont == char() end
end
end
end
end
local function equip(pred)
local tool, equipped = findTool(pred)
if not tool then return nil end
if not equipped then
local h = hum()
if h then h:EquipTool(tool) end
sleep(0.35)
end
return tool
end
local function unequipAll() local h = hum(); if h then h:UnequipTools() end end
local RodLib = {
names = {
BottleRod = { "เบ็ดขวด", "Bottle rod" }, BambooRod = { "คันเบ็ดไม้ไผ่", "Bamboo rod" },
ReelRod = { "เบ็ดรอก", "Reel rod" }, ReelRod2 = { "เบ็ดรอกแดง", "Red reel rod" }, ReelRod3 = { "เบ็ดรอกทอง", "Gold reel rod" },
},
tier = {}, power = {}, odds = {},
}
Cfg.RodChoice = "best"
do
local rc = safeRequire(Config:FindFirstChild("Rods"))
for i, v in ipairs((type(rc) == "table" and rc.Levels) or {}) do
if type(v) == "table" and v.id then
RodLib.tier[v.id] = tonumber(v.level) or i
RodLib.power[v.id] = tonumber(v.power)
local rc5 = v.rarityChances
if type(rc5) == "table" and tonumber(rc5[4]) and tonumber(rc5[5]) then
RodLib.odds[v.id] = { tonumber(rc5[4]), tonumber(rc5[5]) }
end
if not RodLib.names[v.id] and v.displayName then RodLib.names[v.id] = { v.displayName, v.displayName } end
end
end
end
RodLib.list = function()
local seen, out = {}, {}
for _, cont in ipairs({ char(), LP:FindFirstChild("Backpack") }) do
if cont then
for _, t in ipairs(cont:GetChildren()) do
if t:IsA("Tool") and t:GetAttribute("RodLevel") ~= nil then
local id = tostring(t:GetAttribute("RodId") or t.Name)
if not seen[id] then
seen[id] = true
local tier = RodLib.tier[id] or tonumber(t:GetAttribute("RodLevel")) or 0
table.insert(out, { id = id, tool = t, tier = tier })
end
end
end
end
end
table.sort(out, function(a, b) return a.tier > b.tier end)
return out
end
RodLib.name = function(id)
local n = RodLib.names[id]
if not n then return tostring(id) end
return Cfg.Lang == "en" and n[2] or n[1]
end
RodLib.pick = function()
local l = RodLib.list()
if #l == 0 then return nil end
if Cfg.RodChoice ~= "best" then
for _, r in ipairs(l) do if r.id == Cfg.RodChoice then return r end end
end
return l[1]
end
Cfg._RodLib = RodLib
Cfg._SaveFile = "shawtyX_NS_settings.json"
Cfg._savable = function(k)
return type(k) == "string" and k:sub(1, 1) ~= "_" and k ~= "LangIdx" and not table.find(MAIN_MODES, k)
end
Cfg._snap = function()
local t = {}
for k, v in pairs(Cfg) do
local tv = type(v)
if Cfg._savable(k) and (tv == "boolean" or tv == "number" or tv == "string") then t[k] = v end
end
local ok, j = pcall(function() return game:GetService("HttpService"):JSONEncode(t) end)
return ok and j or nil
end
Cfg._load = function()
if not (isfile and readfile) then return end
local ok, t = pcall(function()
if not isfile(Cfg._SaveFile) then return nil end
return game:GetService("HttpService"):JSONDecode(readfile(Cfg._SaveFile))
end)
if not ok or type(t) ~= "table" then return end
for k, v in pairs(t) do
if Cfg._savable(k) and Cfg[k] ~= nil and type(Cfg[k]) == type(v) then Cfg[k] = v end
end
Cfg._loaded = true
end
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local function groundBelow(pos)
rayParams.FilterDescendantsInstances = { char(), workspace:FindFirstChild("OrchardFruit"), workspace:FindFirstChild("OrchardDropped") }
local hit = workspace:Raycast(pos + Vector3.new(0, 4, 0), Vector3.new(0, -90, 0), rayParams)
return hit and hit.Position or nil
end
local function posOf(inst)
if not inst then return nil end
if inst:IsA("BasePart") then return inst.Position end
if inst:IsA("Attachment") then return inst.WorldPosition end
if inst:IsA("Model") then return inst:GetPivot().Position end
return nil
end
local RE = {}
do
local names = { "FishCharge", "CastLine", "HookFish", "MinigameResult", "CancelCast", "FishingEvent", "IllegalChoice",
"FishBucket", "FishFlow", "SellFish", "ReleaseHeldFish", "GetState", "RubberJob", "RubberJobEvent", "StartCut",
"FinishCut", "CancelCut", "PickUpFruit", "QuoteFruit", "SellFruit", "Rebirth", "TrapBeginPull", "TrapPullBeat",
"TrapFinishPull", "TrapAfterPull", "TrapCancelPull", "TrapSellBag", "ShopBuy", "SpearFire", "SpearLand", "GardenAction",
"FeedCage", "UpgradeRaft", "DailyAction", "QuestAction", "MailAction", "FishBookAction", "ServerHop", "GreatCatchChoice" }
for _, n in ipairs(names) do RE[n] = RemotesF:FindFirstChild(n) end
task.spawn(function()
for _, n in ipairs(names) do
if not RE[n] then RE[n] = RemotesF:WaitForChild(n, 15) end
end
end)
end
local function findShopPart(shopId)
local root = hrp()
local best, bestD
for _, pr in ipairs(CollectionService:GetTagged("NS_ShopPrompt")) do
if pr:IsA("ProximityPrompt") and pr:GetAttribute("Shop") == shopId and pr:IsDescendantOf(workspace) then
local part = pr.Parent
if part and part:IsA("Attachment") then part = part.Parent end
if part and part:IsA("BasePart") then
local d = root and (part.Position - root.Position).Magnitude or 0
if not bestD or d < bestD then best, bestD = part, d end
end
end
end
return best
end
local function goFishMarket()
local part = findShopPart("fish_market")
if not part then
local r = hrp()
local spots = { Vector3.new(-24, 6, -22), Vector3.new(394, 6, -17) }
if r then table.sort(spots, function(a, b) return (a - r.Position).Magnitude < (b - r.Position).Magnitude end) end
for _, spot in ipairs(spots) do
setStatus("ไปตลาดปลา...")
arrive(spot)
local t0 = os.clock()
repeat
part = findShopPart("fish_market")
if part then break end
task.wait(0.5)
until not Alive or os.clock() - t0 > 6
if part then break end
end
end
if not part then setStatus("หาแม่ค้าปลาไม่เจอ"); sleep(3); return false end
if arrive((part.CFrame * CFrame.new(0, 0, -4)).Position + Vector3.new(0, 2, 0)) then return true end
setStatus("ไปแม่ค้าปลาไม่ถึง")
sleep(3)
return false
end
Cfg.AutoBuyRod, Cfg.RodKeepMoney = false, 0
RodLib.Econ = safeRequire(Config:FindFirstChild("Economy"))
RodLib.price = function(level)
local e = RodLib.Econ
local t = type(e) == "table" and type(e.Shop) == "table" and e.Shop.Rods
return type(t) == "table" and tonumber(t[level]) or nil
end
RodLib.nextBuy = function()
local l = RodLib.list()
local have = l[1] and l[1].tier or 0
local budget = money() - math.max(0, Cfg.RodKeepMoney or 0)
local pick, pickPrice, nextPrice
for lv = have + 1, 5 do
local p = RodLib.price(lv)
if p then
nextPrice = nextPrice or p
if p <= budget then pick, pickPrice = lv, p end
end
end
return pick, pickPrice, nextPrice
end
RodLib.buyHere = function()
local lv, price = RodLib.nextBuy()
if not lv then return false end
setStatus(("ซื้อเบ็ด Lv%d (฿%d)..."):format(lv, price))
local r = call(RE.ShopBuy, "fish_market", "rod_" .. lv)
dbg("buyRod", { level = lv, price = price, ok = okRes(r), key = keyOf(r) })
if okRes(r) then
Stats.rods += 1
setStatus(("ซื้อเบ็ด Lv%d แล้ว"):format(lv))
sleep(0.6)
return true
end
setStatus("ซื้อเบ็ดไม่ได้: " .. keyOf(r))
sleep(1.5)
return false
end
RodLib.buyTrip = function()
local r = hrp(); if not r then return false end
local lv = RodLib.nextBuy()
if not lv then setStatus("ซื้อเบ็ดไม่ได้: เงินไม่พอ หรือมีเบ็ดดีสุดแล้ว"); return false end
local back = r.Position
setStatus("ไปซื้อเบ็ด...")
if not goFishMarket() then return false end
local ok = RodLib.buyHere()
if Alive then travelTo(back) end
return ok
end
local function buyerPos()
local node = workspace
for _, n in ipairs(BUYER.path or {}) do node = node and node:FindFirstChild(n) end
local base = node and ((node:IsA("Model") and node:GetPivot()) or (node:IsA("BasePart") and node.CFrame)) or nil
if not base then return nil end
local p = (base * CFrame.new(BUYER.promptAt or Vector3.zero)).Position
for _, rad in ipairs({ 0, 4, 8, 12, 16 }) do
for k = 0, (rad == 0 and 0 or 11) do
local a = k * math.pi / 6
local x, z = p.X + math.cos(a) * rad, p.Z + math.sin(a) * rad
local sy = surfaceY(x, z, p.Y)
if sy then
local cand = Vector3.new(x, sy + 3, z)
if not isWaterBelow(cand) then return cand end
end
end
end
return p + Vector3.new(0, 3, 0)
end
local function sellAtFruitBuyer()
setStatus("ไปขายที่พ่อค้าผลไม้/ยาง...")
local p = buyerPos()
if not p then
travelTo((BUYER.fallback or Vector3.new(-670, 12, 1272)) + Vector3.new(0, 4, 0))
sleep(1.5)
p = buyerPos()
end
local arrived
if p then arrived = arrive(p) else arrived = arrive((BUYER.fallback or Vector3.new(-670, 12, 1272)) + Vector3.new(0, 4, 0)) end
if not arrived then
setStatus("ไปพ่อค้าผลไม้ไม่ถึง")
sleep(3)
return false
end
call(RE.QuoteFruit)
sleep(0.4)
local res = call(RE.SellFruit)
if okRes(res) then Stats.sold += 1; setStatus("ขายแล้ว") else setStatus("ขายไม่ได้: " .. keyOf(res)) end
sleep(0.5)
return okRes(res)
end
local function castBlock()
if not CastRules then return nil end
local c = char()
local root = c and c:FindFirstChild("HumanoidRootPart")
local ok, why = pcall(function()
return CastRules.why(LP, c, nil, root and CastRules.nearHole(root.Position) or false)
end)
return ok and why or nil
end
local waterAim = nil
local function waterHitAt(p)
waterParams.FilterDescendantsInstances = { char() }
local hit = workspace:Raycast(p + Vector3.new(0, 30, 0), Vector3.new(0, -90, 0), waterParams)
return hit ~= nil and hit.Material == Enum.Material.Water
end
local function findWaterDir()
local r = hrp(); if not r then return nil end
local best, bestScore = nil, 0
for i = 0, 23 do
local a = i * math.pi / 12
local d = Vector3.new(math.cos(a), 0, math.sin(a))
local score = 0
for _, dist in ipairs({ 8, 12, 16, 20, 25, 30, 36 }) do
if waterHitAt(r.Position + d * dist) then score += 1 end
end
if score > bestScore then best, bestScore = d, score end
end
if best and bestScore >= 3 then waterAim = { dir = best, pos = r.Position }; return best end
return nil
end
local function aimDir()
if Cfg.AutoSea and Cfg._VH then return Cfg._VH.aim() end
local r0 = hrp()
if waterAim and r0 and (r0.Position - waterAim.pos).Magnitude < 6 then
local d = waterAim.dir
if CastRules and CastRules.aimFor then
local ok, d2 = pcall(CastRules.aimFor, LP, char(), d)
if ok and typeof(d2) == "Vector3" then d = d2 end
end
return d
end
waterAim = nil
local cam = workspace.CurrentCamera
local lv = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)
local flat = Vector3.new(lv.X, 0, lv.Z)
local dir
if flat.Magnitude >= 0.001 then dir = flat.Unit else
local r = hrp(); dir = r and r.CFrame.LookVector or Vector3.new(0, 0, -1)
end
if CastRules and CastRules.aimFor then
local ok, d = pcall(CastRules.aimFor, LP, char(), dir)
if ok and typeof(d) == "Vector3" then dir = d end
end
return dir
end
local function solveReel(p)
if not ReelSim then return false, {}, 0 end
local maxSteps = ReelSim.maxSteps(p)
local bestToggles, bestSteps = {}, 0
for _, band in ipairs({ 0.015, 0, 0.03, 0.06, -0.01 }) do
local s = ReelSim.new(p)
local cur, toggles = false, {}
while s.steps < maxSteps do
local fish   = p.v2 and s.shown or s.fishPos
local center = s.zonePos + (p.v2 and s.zs or p.zoneSize) * 0.5
local want = cur
if fish > center + band then want = true elseif fish < center - band then want = false end
if want ~= cur then
if #toggles >= ReelSim.MAX_TOGGLES then break end
cur = want
table.insert(toggles, s.steps)
end
ReelSim.step(s, cur)
if s.broken then break end
if s.progress >= 1 then return true, toggles, s.steps end
if s.progress <= 0 then break end
end
if s.steps > bestSteps then bestToggles, bestSteps = toggles, s.steps end
end
return false, bestToggles, bestSteps
end
local function heldFish() local c = char(); return c and c:FindFirstChild("HeldFish") end
local function hasBucket()
if not BUCKET_TOOL then return false end
local c, bp = char(), LP:FindFirstChild("Backpack")
return (c and c:FindFirstChild(BUCKET_TOOL)) or (bp and bp:FindFirstChild(BUCKET_TOOL))
end
local function bucketFull()
local n, cap = tonumber(LP:GetAttribute("BucketCount")), tonumber(LP:GetAttribute("BucketCap"))
return n and cap and cap > 0 and n >= cap
end
local function getState()
local st = call(RE.GetState)
return type(st) == "table" and type(st.data) == "table" and st.data or nil
end
local function heldId()
local d = getState()
return d and type(d.held) == "table" and d.held.id or nil
end
local function sellFishTrip()
local r = hrp(); if not r then return false end
if not heldFish() and (tonumber(LP:GetAttribute("BucketCount")) or 0) <= 0
and (tonumber(LP:GetAttribute("CrabBagCount")) or 0) <= 0 then
setStatus("ขายไม่ได้: ไม่มีของให้ขาย")
return false
end
local back = r.Position
setStatus("กำลังไปขายปลา...")
if not goFishMarket() then return false end
local sold, why = false, nil
if heldFish() then
local id = heldId()
if id then
local r = call(RE.SellFish, id)
if okRes(r) then sold = true else why = "SellFish " .. keyOf(r) end
end
sleep(0.4)
end
if (tonumber(LP:GetAttribute("BucketCount")) or 0) > 0 then
call(RE.FishBucket, "Quote")
sleep(0.3)
local r = call(RE.FishBucket, "Sell")
if okRes(r) then sold = true else why = "Bucket " .. keyOf(r) end
sleep(0.4)
end
if (tonumber(LP:GetAttribute("CrabBagCount")) or 0) > 0 then
local r = call(RE.TrapSellBag)
if okRes(r) then sold = true end
sleep(0.3)
end
if (tonumber(LP:GetAttribute("BucketCount")) or 0) > 0 or heldFish() then
local q = call(RE.FishFlow, "SellQuote")
if okRes(q) and type(q.data) == "table" then
local ids, keys = {}, {}
for _, src in ipairs(q.data.sources or {}) do
for _, it in ipairs(src.items or {}) do
if it.refuse == nil then
if src.kind == "crab" then table.insert(keys, it.key) else table.insert(ids, it.id) end
end
end
end
if #ids > 0 or #keys > 0 then
local r = call(RE.FishFlow, "SellAll", ids, keys)
if okRes(r) then sold = true else why = "SellAll " .. keyOf(r) end
end
elseif q then
why = why or ("SellQuote " .. keyOf(q))
end
end
if sold then
Stats.sold += 1; Stats.sinceSell = 0
setStatus("ขายปลาแล้ว")
else
setStatus("ขายไม่ได้: " .. tostring(why or "ไม่มีของให้ขาย"))
sleep(2)
end
sleep(0.4)
if Alive and Cfg.AutoBuyRod then pcall(RodLib.buyHere) end
if Alive then travelTo(back) end
return sold
end
local function priceFilter()
local min = tonumber(Cfg.FishMinPrice) or 0
local hf = heldFish()
if min <= 0 or not hf then return false end
local st = getState()
local held = st and st.held
if type(held) ~= "table" or not held.id then return false end
local price = tonumber(st.heldPrice) or tonumber(held.price)
if not price then
local fm = safeRequire(Shared:FindFirstChild("FishMath"))
if fm and fm.catchPrice then local ok, v = pcall(fm.catchPrice, held); if ok then price = tonumber(v) end end
end
if not price or price >= min then return false end
if Cfg.FishKeepRare then
local fc = safeRequire(Config:FindFirstChild("Fish"))
local sp = fc and fc.Species and fc.Species[held.species]
local rar = sp and tostring(sp.rarity or sp.tier or "")
if rar == "Epic" or rar == "Legendary" or (tonumber(sp and sp.rarity) or 0) >= 4 or held.mutation and held.mutation ~= "Normal" then return false end
end
setStatus(("ปล่อยปลาราคาต่ำ ฿%d (ตั้งไว้ ≥ ฿%d)"):format(math.floor(price), math.floor(min)))
call(RE.ReleaseHeldFish, "Release", held.id)
local t = os.clock()
while Alive and heldFish() and os.clock() - t < 2.5 do task.wait(0.08) end
Stats.released = (Stats.released or 0) + 1
return heldFish() == nil
end
local function handleHeld()
if priceFilter() then return true end
if Cfg.AutoSea and Cfg._VH then return Cfg._VH.storeHeld() end
local hf = heldFish()
if not hf then return true end
if Cfg.AutoBucket and hf:GetAttribute("BucketOk") == true and hasBucket() and not bucketFull() then
setStatus("ใส่ปลาลงถัง...")
call(RE.FishBucket, "Put")
local t = os.clock()
while Alive and heldFish() and os.clock() - t < 3 do task.wait(0.1) end
if not heldFish() then return true end
end
if Cfg.AutoSell then
sellFishTrip()
if not heldFish() then return true end
end
if Cfg.ReleaseBig then
local id = heldId()
if id then
setStatus("ปล่อยปลาที่ถืออยู่...")
call(RE.ReleaseHeldFish, "Release", id)
local t = os.clock()
while Alive and heldFish() and os.clock() - t < 3 do task.wait(0.1) end
end
if not heldFish() then return true end
end
setStatus("มือเต็ม: เปิด Auto Sell หรือ ปล่อยปลา")
return false
end
local lastSellTry = -math.huge
local function needSell()
if Cfg.AutoSea then return false end
if not Cfg.AutoSell or os.clock() - lastSellTry < 15 then return false end
if Cfg.SellEvery > 0 and Stats.sinceSell >= Cfg.SellEvery then return true end
return bucketFull()
end
RE.FishingEvent = RE.FishingEvent or RemotesF:WaitForChild("FishingEvent", 10)
if RE.FishingEvent then
track(RE.FishingEvent.OnClientEvent:Connect(function(kind, data)
data = data or {}
if kind == "Bite" and data.castId then
BiteFor[data.castId] = { window = tonumber(data.window) or 1.2 }
elseif (kind == "Lost" or kind == "Ended") and data.castId then
EndFor[data.castId] = kind
elseif kind == "Caught" and type(data.fish) == "table" then
Stats.caught += 1
Stats.sinceSell += 1
if data.fish.illegal and data.fish.id then
task.spawn(call, RE.IllegalChoice, data.fish.id, Cfg.KeepIllegal and "Keep" or "Release")
end
local g = data.great
if type(g) == "table" and g.tier then
Stats.great += 1
if Cfg.AutoGreatKeep and g.token and data.fish.id then
task.spawn(call, RE.GreatCatchChoice or "GreatCatchChoice", data.fish.id, "Keep", g.token)
end
end
end
end))
end
local function resetCast()
if Charging then
Charging = false
pcall(function() RE.FishCharge:FireServer(false) end)
end
CurCast = nil
end
local function fishOnce()
if not handleHeld() then sleep(1); return end
if needSell() then lastSellTry = os.clock(); sellFishTrip() end
if not Alive or not (Cfg.AutoFish or Cfg.AutoSea) then return end
local rod = RodLib.pick()
if not rod then setStatus("ไม่พบเบ็ดใน Backpack"); sleep(1.5); return end
if not equip(function(t) return t == rod.tool end) then setStatus("ไม่พบเบ็ดใน Backpack"); sleep(1.5); return end
local why = castBlock()
if why then setStatus("เหวี่ยงไม่ได้: " .. tostring(why)); sleep(1); return end
if bucketFull() and not Cfg.AutoSell and not Cfg.AutoSea then
setStatus("ถังเต็ม: เปิด \"ขายเมื่อถังเต็ม\" หรือกด ขายตอนนี้"); sleep(3); return
end
setStatus("ชาร์จเบ็ด...")
Charging = true
pcall(function() RE.FishCharge:FireServer(true) end)
local power = math.clamp(Cfg.Power, 0.1, 1)
if not sleep(CHARGE_TIME * power + 0.05 + math.random() * 0.1) then return end
local res = call(RE.CastLine, power, aimDir())
if not (okRes(res) and res.args and res.args.castId) then
resetCast()
local k = keyOf(res)
if Cfg.AutoSea and Cfg._VH then Cfg._VH.castFail(k); return end
if k == "CAST_NO_WATER" then
local d = findWaterDir()
local r = hrp()
if d and r then
pcall(function() r.CFrame = CFrame.lookAt(r.Position, r.Position + d) end)
setStatus("หันหาน้ำแล้ว เหวี่ยงใหม่...")
sleep(0.6); return
end
setStatus("เหวี่ยงไม่ได้: ไม่มีน้ำรอบตัว ไปยืนริมน้ำ"); sleep(4); return
end
if k == "BUCKET_FULL" then
if Cfg.AutoSell then
lastSellTry = os.clock(); sellFishTrip()
else
setStatus("ถังเต็ม: เปิด \"ขายเมื่อถังเต็ม\" หรือกด ขายตอนนี้"); sleep(8)
end
return
end
setStatus("เหวี่ยงไม่สำเร็จ: " .. k); sleep(1.2); return
end
Charging = false
if Cfg._VH then Cfg._VH.failN = 0 end
local castId = res.args.castId
CurCast = castId
setStatus("รอปลากินเหยื่อ...")
local t0 = os.clock()
while Alive and (Cfg.AutoFish or Cfg.AutoSea) and not BiteFor[castId] and not EndFor[castId] and os.clock() - t0 < 90 do task.wait(0.05) end
if not Alive then return end
if not (Cfg.AutoFish or Cfg.AutoSea) or not BiteFor[castId] then
if not EndFor[castId] then call(RE.CancelCast) end
BiteFor[castId], EndFor[castId], CurCast = nil, nil, nil
return
end
sleep(math.min(BiteFor[castId].window * 0.35, 0.3) + math.random() * 0.12)
local hook = call(RE.HookFish, castId)
if not (okRes(hook) and hook.args and hook.args.params) then
setStatus("ตวัดเบ็ดพลาด")
BiteFor[castId], EndFor[castId], CurCast = nil, nil, nil
sleep(0.8)
return
end
setStatus("กำลังดึงปลา...")
local won, toggles, steps = solveReel(hook.args.params)
local waitT = steps * (ReelSim and ReelSim.STEP or 1 / 60) + 0.25
local t1 = os.clock()
while Alive and os.clock() - t1 < waitT and EndFor[castId] ~= "Lost" do task.wait(0.05) end
if not Alive then return end
if EndFor[castId] ~= "Lost" then
if not okRes(call(RE.MinigameResult, castId, won, toggles, steps)) then Stats.lost += 1 end
else
Stats.lost += 1
end
BiteFor[castId], EndFor[castId], CurCast = nil, nil, nil
setStatus(won and "ได้ปลา!" or "ปลาหลุด")
sleep(0.9 + math.random() * 0.4)
end
local function myTraps()
local list = {}
local f = workspace:FindFirstChild("CrabTraps")
if not f then return list end
for _, m in ipairs(f:GetChildren()) do
if m:IsA("Model") and m:GetAttribute("OwnerUserId") == LP.UserId and m:GetAttribute("TrapId") then
table.insert(list, m)
end
end
return list
end
local function trapReady(m)
if m:GetAttribute("State") ~= "Deployed" then return false end
local items = tonumber(m:GetAttribute("Items")) or 0
return items >= Cfg.CrabMinItems or (m:GetAttribute("BaitDone") == true and items > 0)
end
local function crabBagFull()
local n, cap = tonumber(LP:GetAttribute("CrabBagCount")) or 0, tonumber(LP:GetAttribute("CrabBagCap")) or 0
return cap > 0 and n >= cap * (Cfg.CrabSellPct / 100), n
end
local function crabSellTrip()
setStatus("ไปขายปู...")
if not goFishMarket() then return end
local r = call(RE.TrapSellBag)
if okRes(r) then Stats.sold += 1; setStatus("ขายปูแล้ว") else setStatus("ขายปูไม่ได้: " .. keyOf(r)) end
if Cfg.CrabBuyBait then
for _ = 1, 4 do
if (tonumber(LP:GetAttribute("BaitChunk")) or 0) >= 15 then break end
if not okRes(call(RE.ShopBuy, "fish_market", "bait_chunk")) then break end
sleep(0.5)
end
end
end
local badTrap = {}
local function pullTrap(m)
local id = m:GetAttribute("TrapId") or m.Name
local float = m:FindFirstChild("Float", true)
local fp = posOf(float) or posOf(m)
if not fp then return end
setStatus("ไปกู้ไซปู " .. tostring(id))
local surface = tonumber(m:GetAttribute("SurfaceY")) or fp.Y
local spot = Vector3.new(fp.X + 5, surface + 4, fp.Z)
if not arrive(spot, true) then goSafe(); return end
Pulling = id
local b = call(RE.TrapBeginPull, id)
if not okRes(b) then
setStatus("กู้ไม่ได้: " .. keyOf(b)); Pulling = nil
badTrap[id] = os.clock() + 45
goSafe(); sleep(1); return
end
local a = type(b.args) == "table" and b.args or {}
local beats = tonumber(a.beats) or 3
local gap = math.max(tonumber(a.autoGap) or 0.75, 0.5)
setStatus("กำลังดึงไซ...")
for _ = 1, beats do
if not sleep(gap + math.random() * 0.12) then return end
call(RE.TrapPullBeat, id, true, nil)
end
sleep(1.6)
local fin = call(RE.TrapFinishPull, id, 0)
Pulling = nil
if okRes(fin) then
Stats.crabPulls += 1
sleep(0.6)
local bait = "Fold"
if Cfg.CrabRebait then
if (tonumber(LP:GetAttribute("BaitChunk")) or 0) > 0 then bait = "Chunk"
elseif (tonumber(LP:GetAttribute("BaitSmallFish")) or 0) > 0 then bait = "Fish" end
end
call(RE.TrapAfterPull, id, bait)
setStatus("กู้ไซสำเร็จ (" .. bait .. ")")
else
setStatus("กู้ไซพลาด: " .. keyOf(fin))
badTrap[id] = os.clock() + 45
end
sleep(0.8)
end
local function crabOnce()
if Cfg.MoveMode == 4 then setStatus("เดินปกติไปกลางน้ำไม่ได้ (ไซปู/ฉมวกต้องใช้โหมดอื่น)"); sleep(3); return end
local full = crabBagFull()
if full then crabSellTrip(); return end
local traps, ready = myTraps(), nil
local r = hrp()
local bestD
for _, m in ipairs(traps) do
local tid = m:GetAttribute("TrapId") or m.Name
if trapReady(m) and not (badTrap[tid] and os.clock() < badTrap[tid]) then
local p = posOf(m)
local d = (r and p) and (p - r.Position).Magnitude or 0
if not bestD or d < bestD then ready, bestD = m, d end
end
end
if ready then pullTrap(ready); return end
local _, n = crabBagFull()
goSafe()
if #traps == 0 then setStatus("ยังไม่มีไซในน้ำ (วางไซเองก่อน 1 ครั้ง)"); sleep(4); return end
if n > 0 and Cfg.CrabSellPct <= 1 then crabSellTrip(); return end
setStatus(("รอไซเต็ม (%d ลูก)"):format(#traps))
sleep(5)
end
local function chiselOn()
if OrchardCfg.chiselOn then local ok, v = pcall(OrchardCfg.chiselOn); if ok then return v end end
return false
end
pcall(function() if OrchardCfg.applyChisel then OrchardCfg.applyChisel() end end)
local function typeAllowed(t)
return (t == "Durian" and Cfg.OrchDurian) or (t == "Palm" and Cfg.OrchPalm)
or (t == "Sator" and Cfg.OrchSator) or (t == "Coconut" and Cfg.OrchCoconut)
end
local function reachOf(t)
local ty = ORCH_TYPES[t]
if t == "Palm" and chiselOn() then return 6.5 end
return (ty and tonumber(ty.reach)) or 9
end
local function toolFor(t)
if t == "Palm" and chiselOn() then return "Chisel" end
return "Pole"
end
local function fruitTip(m)
local tip = m:GetAttribute("Tip")
if typeof(tip) == "Vector3" then return tip end
local pp = m.PrimaryPart
return pp and (pp.Position + Vector3.new(0, pp.Size.Y / 2, 0)) or nil
end
local badFruit = {}
local function isBad(name) return badFruit[name] and os.clock() < badFruit[name] end
local function ownerPositions()
local list = {}
for _, npc in ipairs(CollectionService:GetTagged("OrchardOwnerNpc")) do
local part = npc:IsA("Model") and (npc:FindFirstChild("HumanoidRootPart") or npc.PrimaryPart) or (npc:IsA("BasePart") and npc)
if part and part:IsDescendantOf(workspace) then table.insert(list, part.Position) end
end
return list
end
local function ownerNear(p, dist)
if not Cfg.AvoidOwner then return false end
for _, op in ipairs(ownerPositions()) do
if (Vector3.new(op.X, 0, op.Z) - Vector3.new(p.X, 0, p.Z)).Magnitude < dist then return true end
end
return false
end
local SIGHT = OwnersCfg.Sight or { range = 60, nightRange = 35, fov = 110 }
local LightingSvc = game:GetService("Lighting")
local function isNight()
local nf, nt = tonumber(SIGHT.nightFrom), tonumber(SIGHT.nightTo)
local t = LightingSvc.ClockTime
if not (nf and nt) or nf > 24 or nt > 24 then nf, nt = 18.5, 5.5 end
if nf > nt then return t >= nf or t < nt end
return t >= nf and t < nt
end
local function sightRange() return isNight() and (tonumber(SIGHT.nightRange) or 35) or (tonumber(SIGHT.range) or 60) end
local function hearRange()
local base = tonumber(OrchardCfg.Fall and OrchardCfg.Fall.hearRange) or 70
local nm = tonumber(OwnersCfg.Hearing and OwnersCfg.Hearing.nightMult) or 1.2
return isNight() and base * nm or base
end
local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude
sightParams.RespectCanCollide = false
local function ownerParts()
local list = {}
for _, npc in ipairs(CollectionService:GetTagged("OrchardOwnerNpc")) do
local part = npc:IsA("Model") and (npc:FindFirstChild("HumanoidRootPart") or npc.PrimaryPart) or (npc:IsA("BasePart") and npc)
if part and part:IsDescendantOf(workspace) then table.insert(list, { part = part, model = npc }) end
end
return list
end
local function ownerSees(p, margin)
margin = margin or 10
local range = sightRange() + margin
for _, o in ipairs(ownerParts()) do
local op = o.part.Position
local d = (Vector3.new(p.X, 0, p.Z) - Vector3.new(op.X, 0, op.Z)).Magnitude
if d < 14 then return true, d end
if d <= range then
local look = o.part.CFrame.LookVector * Vector3.new(1, 0, 1)
local to = Vector3.new(p.X - op.X, 0, p.Z - op.Z)
local ang = (look.Magnitude > 0.1 and to.Magnitude > 0.1) and math.deg(math.acos(math.clamp(look.Unit:Dot(to.Unit), -1, 1))) or 0
if ang <= (tonumber(SIGHT.fov) or 110) / 2 + 15 then
sightParams.FilterDescendantsInstances = { o.model, char(), workspace:FindFirstChild("OrchardFruit"), workspace:FindFirstChild("OrchardDropped") }
local eye = op + Vector3.new(0, 1.5, 0)
local hit = workspace:Raycast(eye, (p + Vector3.new(0, 1.5, 0)) - eye, sightParams)
local blocked = hit and hit.Instance and hit.Instance.Transparency < 0.6 and hit.Instance.CanCollide
if not blocked then return true, d end
end
end
end
return false, nil
end
local function isWanted()
return LP:GetAttribute("ThiefTag") == true or (tonumber(LP:GetAttribute("WantedStars")) or 0) > 0
or LP:GetAttribute("Jailed") == true or LP:GetAttribute("InJail") == true
end
hotSite = {}
table.insert(Threads, task.spawn(function()
while Alive do
local r = hrp()
local s = r and siteAt(r.Position)
if s then Cfg._lastSite = s.id end
task.wait(1)
end
end))
track(LP:GetAttributeChangedSignal("WantedStars"):Connect(function()
if (tonumber(LP:GetAttribute("WantedStars")) or 0) > 0 and Cfg._lastSite then hotSite[Cfg._lastSite] = os.clock() + 180 end
local r = hrp()
local ds = {}
if r then for _, op in ipairs(ownerPositions()) do table.insert(ds, math.floor(flatDist(op, r.Position))) end end
local crimes = LP:GetAttribute("WantedCrimes")
dbg("wanted", { stars = LP:GetAttribute("WantedStars"), crimes = tostring(crimes), owners = ds,
carrying = LP:GetAttribute("Carrying"), thief = LP:GetAttribute("ThiefTag"), heat = LP:GetAttribute("Heat") })
end))
local Danger, Fleeing = false, false
table.insert(Threads, task.spawn(function()
while Alive do
local r = hrp()
if Cfg.AutoOrchard and Cfg.AvoidOwner and r then
local inside = siteAt(r.Position) ~= nil
local seen, d = ownerSees(r.Position, 5)
local close = ownerNear(r.Position, 35)
local loot = LP:GetAttribute("Carrying") == "Fruit"
Danger = (inside and (seen or close)) or (d ~= nil and d < 20)
or (loot and (seen or ownerNear(r.Position, sightRange() + 20))) or false
AbortMove = Danger and not Fleeing
else
Danger = false
AbortMove = false
end
task.wait(0.15)
end
end))
local function fleeOrchard(reason)
local r = hrp(); if not r then return end
setStatus("⚠ " .. reason .. " หนีออกจากสวน")
if Cutting then Cutting = false; task.spawn(call, RE.CancelCut) end
Fleeing = true
AbortMove = false
pcall(function()
local s = siteAt(r.Position)
local owners = ownerPositions()
local target
local function runAway()
local rr = hrp(); if not rr then return end
local push = Vector3.zero
for _, op in ipairs(ownerPositions()) do
local v = Vector3.new(rr.Position.X - op.X, 0, rr.Position.Z - op.Z)
local d = v.Magnitude
if d < 150 and d > 0.1 then push += v.Unit * (150 - d) end
end
if push.Magnitude < 0.1 then push = Vector3.new(1, 0, 0) end
for _, ang in ipairs({ 0, 30, -30, 60, -60, 90, -90 }) do
local p = rr.Position + rotY(push.Unit, ang) * 70
local gp = groundPoint(p.X, p.Z, rr.Position.Y)
if not isWaterBelow(gp) then travelTo(gp); return end
end
end
if s and s.gates and #s.gates > 0 then
local best
for _, g in ipairs(s.gates) do
local ins, out = gatePoints(s, g)
if out then
local away = math.huge
for _, op in ipairs(owners) do away = math.min(away, flatDist(op, ins)) end
if away == math.huge then away = 200 end
local score = away * 1.5 - flatDist(r.Position, ins)
if not best or score > best then best, target = score, out end
end
end
end
if target then
local center = Vector3.new((s.fence.minX + s.fence.maxX) / 2, target.Y, (s.fence.minZ + s.fence.maxZ) / 2)
local away = target - center
travelTo(away.Magnitude > 1 and (target + away.Unit * 25) or target)
elseif #owners > 0 then
runAway()
end
local calm, t0 = 0, os.clock()
while Alive and Cfg.AutoOrchard and os.clock() - t0 < 45 do
local rr = hrp(); if not rr then break end
local loot = LP:GetAttribute("Carrying") == "Fruit"
if ownerNear(rr.Position, loot and (sightRange() + 15) or 30) then
setStatus("เจ้าของเดินเข้ามา หนีต่อ...")
runAway(); calm = 0
end
rr = hrp(); if not rr then break end
if ownerSees(rr.Position, 15) or ownerNear(rr.Position, 60) then calm = 0 else calm += 0.5 end
if calm >= 6 then break end
setStatus("รอเจ้าของสวนเดินไปไกล...")
task.wait(0.5)
end
end)
Fleeing = false
AbortMove = false
end
local lastWatchPos, lastWatchHover = nil, nil
table.insert(Threads, task.spawn(function()
while Alive do
local r, h = hrp(), hum()
if r and h and h.Health > 0 then
local p = r.Position
if lastWatchPos and not traveling and hoverPos == lastWatchHover then
local d = (p - lastWatchPos).Magnitude
if d > 20 then
local why = {}
for _, op in ipairs(ownerPositions()) do
if (op - lastWatchPos).Magnitude < 45 then table.insert(why, "เจ้าของสวนอยู่ใกล้"); break end
end
if siteAt(lastWatchPos) ~= siteAt(p) then table.insert(why, "ข้ามรั้วสวน") end
setStatus(("ถูกเกมดึงกลับ %d studs%s"):format(math.floor(d), #why > 0 and (" (" .. table.concat(why, ", ") .. ")") or ""))
end
end
lastWatchPos, lastWatchHover = p, hoverPos
else
lastWatchPos = nil
end
task.wait(0.1)
end
end))
local function isGiantFruit(m, p)
for _, v in pairs(m:GetAttributes()) do
if v == "Giant_Durian" or v == "GiantDurian" then return true end
end
if p then
for _, g in ipairs(CollectionService:GetTagged("GiantDurian")) do
local gp = g:IsA("Model") and g:GetPivot().Position or (g:IsA("BasePart") and g.Position)
if gp and flatDist(gp, p) < 45 then return true end
end
end
return false
end
local function nextOrchardTarget(onlyType)
local r = hrp(); if not r then return nil end
local best, bestD, bestKind
Cfg._ownerBlocked = 0
local function consider(m, kind, p)
local t = m:GetAttribute("TreeType")
if not typeAllowed(t) or (onlyType and t ~= onlyType) or isBad(m.Name) or not p then return end
if isGiantFruit(m, p) then return end
Cfg._ownerBlocked += 1
local site = siteAt(p)
if t == "Durian" and site == nil then return end
if site then
if hotSite[site.id] and os.clock() < hotSite[site.id] then return end
local hm = site.home
if typeof(hm) == "Vector2" and flatDist(Vector3.new(hm.X, 0, hm.Y), p) < 90 then return end
end
if ownerNear(p, Cfg.OwnerAvoid) then return end
if kind == "tree" and ownerNear(p, math.max(Cfg.OwnerAvoid, hearRange() + 20)) then return end
if Cfg.AvoidOwner and ownerSees(p, 25) then return end
Cfg._ownerBlocked -= 1
local d = (p - r.Position).Magnitude
if kind == "drop" and Cfg.OrchPreferDropped then d = d * 0.5 end
if not bestD or d < bestD then best, bestD, bestKind = m, d, kind end
end
local dropped = workspace:FindFirstChild("OrchardDropped")
if dropped then
for _, m in ipairs(dropped:GetChildren()) do
if m:IsA("Model") and m:FindFirstChild("Body") and not m:GetAttribute("Falling") then consider(m, "drop", posOf(m)) end
end
end
local fruit = workspace:FindFirstChild("OrchardFruit")
if fruit then
for _, m in ipairs(fruit:GetChildren()) do
local t = m:GetAttribute("TreeType")
if m:IsA("Model") and t ~= "Rubber" and t ~= "Coconut" and m:GetAttribute("FruitId")
and not m:GetAttribute("SackTc") and not m:GetAttribute("Cutting") and not m:GetAttribute("ClimbCut") then
consider(m, "tree", fruitTip(m))
end
end
end
return best, bestKind, bestD
end
local function pickUp(m)
local p = posOf(m); if not p then return false end
local r = hrp()
if r and (r.Position - p).Magnitude > 4 then
if not arrive(p + Vector3.new(1.5, 3, 0)) then
badFruit[m.Name] = os.clock() + 60
return false
end
end
r = hrp()
if not r or (r.Position - p).Magnitude > 7.5 then badFruit[m.Name] = os.clock() + 60; return false end
stopWalking()
unequipAll()
local before = LP:GetAttribute("Carrying")
local res = call(RE.PickUpFruit, m.Name)
if not okRes(res) then badFruit[m.Name] = os.clock() + 30; setStatus("เก็บไม่ได้: " .. keyOf(res)); return false end
local t = os.clock()
while Alive and os.clock() - t < 2 and LP:GetAttribute("Carrying") == before and m.Parent do task.wait(0.1) end
Stats.fruit += 1
return true
end
local function cutFruit(m)
local name, t, tip = m.Name, m:GetAttribute("TreeType"), fruitTip(m)
if not tip then return end
local need = toolFor(t)
if not findTool(function(x) return x:GetAttribute("HarvestTool") == need end) and need ~= "Chisel" then
setStatus("ไม่มี " .. need .. " ใน Backpack"); badFruit[name] = os.clock() + 20; sleep(1); return
end
local reach = reachOf(t)
local r = hrp()
if not r or ((r.Position + Vector3.new(0, 1.5, 0)) - tip).Magnitude > reach - 1 then
setStatus("ไปที่ต้น " .. t .. "...")
local base = groundBelow(tip + Vector3.new(2.5, 0, 2.5)) or groundBelow(tip)
local stand = (base and (tip.Y - base.Y) < reach + 1) and (base + Vector3.new(0, 3, 0))
or (tip - Vector3.new(0, math.min(reach - 2.5, 8), 0) + Vector3.new(1.5, 0, 1.5))
arrive(stand)
r = hrp()
if not r or ((r.Position + Vector3.new(0, 1.5, 0)) - tip).Magnitude > reach then badFruit[name] = os.clock() + 60; return end
end
stopWalking()
if not m.Parent then return end
if ownerNear(tip, math.max(hearRange() + 15, Cfg.OwnerAvoid)) then
setStatus("เจ้าของอยู่ในระยะได้ยิน ข้ามลูกนี้")
badFruit[name] = os.clock() + 25; sleep(0.5); return
end
do
local ds = {}
for _, op in ipairs(ownerPositions()) do table.insert(ds, math.floor(flatDist(op, tip))) end
local attrs = {}
for k, v in pairs(m:GetAttributes()) do attrs[k] = tostring(v) end
dbg("cut", { tree = t, owners = ds, hear = hearRange(), night = isNight(), site = (siteAt(tip) or {}).id,
giantTags = #CollectionService:GetTagged("GiantDurian"), attrs = attrs, pos = { math.floor(tip.X), math.floor(tip.Z) } })
end
equip(function(x) return x:GetAttribute("HarvestTool") == need end)
setStatus("สอย " .. t .. "...")
local res = call(RE.StartCut, name)
if not okRes(res) then setStatus("สอยไม่ได้: " .. keyOf(res)); badFruit[name] = os.clock() + 30; sleep(0.6); return end
Cutting = true
local cut = tonumber(res.args and res.args.cutTime) or 3
local tEnd = os.clock() + cut + 0.15 + math.random() * 0.2
while Alive and os.clock() < tEnd do
if Danger or isWanted() then
badFruit[name] = os.clock() + 120
fleeOrchard(isWanted() and "ถูกตามจับ" or "เจ้าของสวนเห็น")
return
end
if ownerNear(tip, hearRange() + 3) then
Cutting = false; task.spawn(call, RE.CancelCut)
badFruit[name] = os.clock() + 25
setStatus("เจ้าของเดินเข้าใกล้ ยกเลิกสอย")
sleep(0.5); return
end
task.wait(0.1)
end
if not Alive then return end
local fin = call(RE.FinishCut, name)
Cutting = false
if not okRes(fin) then setStatus("สอยไม่สำเร็จ: " .. keyOf(fin)); badFruit[name] = os.clock() + 30; return end
local dropped = workspace:FindFirstChild("OrchardDropped")
local t0 = os.clock()
local d
while Alive and os.clock() - t0 < 5 do
d = dropped and dropped:FindFirstChild(name)
if d and not d:GetAttribute("Falling") then break end
task.wait(0.1)
end
if d and d.Parent then sleep(0.3); pickUp(d) end
end
local noTargetSince = nil
local function orchardOnce()
if heldFish() then setStatus("ถือปลาอยู่ วางปลาก่อน"); sleep(1.5); return end
local rNow = hrp()
if isWanted() then
if rNow and siteAt(rNow.Position) then fleeOrchard("ถูกตามจับ") end
setStatus("ติดดาว/ถูกตามจับ รอให้หายก่อนค่อยขโมยต่อ")
sleep(5)
return
end
if Danger then fleeOrchard("เจ้าของสวนเห็น"); return end
if Cfg.OrchNightOnly and not isNight() then
if rNow and siteAt(rNow.Position) and LP:GetAttribute("Carrying") ~= "Fruit" then fleeOrchard("ยังไม่มืด") end
if LP:GetAttribute("Carrying") ~= "Fruit" then
setStatus("รอกลางคืน (ตั้งค่า: ขโมยเฉพาะกลางคืน)")
sleep(5)
return
end
end
local carrying = LP:GetAttribute("Carrying")
if carrying ~= nil and carrying ~= "Fruit" then setStatus("มือไม่ว่าง: " .. tostring(carrying)); sleep(1.5); return end
if carrying == "Fruit" then
local room = tonumber(LP:GetAttribute("CarryStackRoom")) or 0
local st = LP:GetAttribute("CarryStackType")
if room > 0 and st then
local m, kind, d = nextOrchardTarget(st)
if m and d and d < 120 then
if kind == "drop" then pickUp(m) else cutFruit(m) end
return
end
end
sellAtFruitBuyer()
return
end
local m, kind = nextOrchardTarget(nil)
if not m then
noTargetSince = noTargetSince or os.clock()
if (Cfg._ownerBlocked or 0) > 0 then
setStatus(("รอเจ้าของสวนเดินห่าง (มีผล %d ลูก แต่เจ้าของอยู่ใกล้)"):format(Cfg._ownerBlocked))
else
setStatus("ไม่เจอผลไม้ (เข้าใกล้สวนก่อน)")
end
sleep(2)
return
end
noTargetSince = nil
if kind == "drop" then pickUp(m) else cutFruit(m) end
end
local function nextLatexCup()
local f = workspace:FindFirstChild("OrchardFruit"); if not f then return nil end
local r = hrp(); if not r then return nil end
local best, bestD
for _, pr in ipairs(f:GetDescendants()) do
if pr:IsA("ProximityPrompt") and pr.Name == "LatexPrompt" and pr.Enabled and not pr:GetAttribute("Busy") then
local spot = pr.Parent
local cup = spot and spot.Parent
if cup and cup:FindFirstChild("Body") and not isBad(cup.Name) then
local p = posOf(spot)
if p then
local d = (p - r.Position).Magnitude
if not bestD or d < bestD then best, bestD = { cup = cup, pos = p }, d end
end
end
end
end
return best
end
local function latexOnce()
if LP:GetAttribute("Job") ~= nil then setStatus("ออกจากงานกรีดยางก่อน (มี Job อยู่)"); sleep(2); return end
if heldFish() then setStatus("ถือปลาอยู่"); sleep(1.5); return end
local can = findTool(function(t) return t:GetAttribute("HarvestTool") == "Can" end)
if not can then setStatus("ไม่มีกระป๋องยาง (Rubber Can)"); sleep(2); return end
local cups = tonumber(can:GetAttribute("Cups")) or 0
local cap = (RUBBER_T.can and RUBBER_T.can.capacity) or 3
local target = nextLatexCup()
if cups >= cap or (cups > 0 and not target) then sellAtFruitBuyer(); return end
if not target then setStatus("ไม่มีถ้วยยางเต็ม รอ..."); sleep(3); return end
local r = hrp()
if r and (r.Position - target.pos).Magnitude > 4 then arrive(target.pos + Vector3.new(1.5, 1, 1.5)) end
equip(function(t) return t:GetAttribute("HarvestTool") == "Can" end)
setStatus("เก็บน้ำยาง...")
local res = call(RE.StartCut, target.cup.Name)
if not okRes(res) then setStatus("เก็บยางไม่ได้: " .. keyOf(res)); badFruit[target.cup.Name] = os.clock() + 30; sleep(0.6); return end
Cutting = true
if not sleep((tonumber(res.args and res.args.cutTime) or 2) + 0.2 + math.random() * 0.2) then return end
local fin = call(RE.FinishCut, target.cup.Name)
Cutting = false
if okRes(fin) then Stats.latex += 1 else badFruit[target.cup.Name] = os.clock() + 30 end
sleep(0.3)
end
local tappedAt = {}
local function onShift() return LP:GetAttribute("Job") == (RubberCfg.JOB_ID or "Rubber") end
local function miniOn()
if RubberCfg.miniOn then local ok, v = pcall(RubberCfg.miniOn); if ok then return v end end
return ReplicatedStorage:GetAttribute("RubberTapMiniLiveOn") == true
end
local function rubberDesk()
local f = workspace:FindFirstChild("RubberJob")
f = f and f:FindFirstChild("RubberJobDesk")
f = f and f:FindFirstChild("RubberJobPrompt")
return (f and f:IsA("ProximityPrompt")) and f or nil
end
local function tapSpot(tree)
local cup = tree:FindFirstChild(CUP_PART, true)
if not (cup and cup:IsA("BasePart")) then return nil end
return (cup.CFrame * CFrame.new(-CUP_CENTER) * CFrame.new(TAP.spot)).Position
end
local function treeFree(tree)
if (tonumber(tree:GetAttribute("FruitCount")) or 0) > 0 then return false end
local by = tree:GetAttribute("JobTapBy")
if by ~= nil and by ~= LP.UserId then return false end
local t = tappedAt[tree]
return not (t and os.clock() - t < (TAP.rest or 480) + 2)
end
local function nextRubberTree()
local r = hrp(); if not r then return nil end
local best, bestD
for _, tree in ipairs(CollectionService:GetTagged(OrchardCfg.TAG or "HarvestTree")) do
if tree:IsA("Model") and tree:GetAttribute("TreeType") == "Rubber" and tree:IsDescendantOf(workspace) and treeFree(tree) then
local spot = tapSpot(tree)
if spot then
local d = (spot - r.Position).Magnitude
if not bestD or d < bestD then best, bestD = tree, d end
end
end
end
return best, bestD
end
local function makeKnifeTrace(spanMs)
local trace = {}
local minStep = (MINI.uTo - MINI.uFrom) / TRACE_STEPS / MINI.maxSpeed * 1000
local avg = math.max(minStep * 1.6, spanMs / TRACE_STEPS)
local t = math.random(25, 70)
local off = math.random(-4, 4)
local bandMax = math.floor((MINI.band or 0.14) * 100) - 3
for i = 1, TRACE_STEPS do
if i > 1 then t += math.floor(avg * (0.7 + math.random() * 0.6) + 0.5) end
off = math.clamp(off + math.random(-3, 3), -bandMax, bandMax)
table.insert(trace, t)
table.insert(trace, off)
end
return trace
end
local function cancelTap()
if Tapping then
Tapping = false
pcall(function() RE.RubberJobEvent:FireServer("TapCancel") end)
end
end
local function rubberOnce()
if not onShift() then
local desk = rubberDesk()
if not desk then setStatus("ไม่พบโต๊ะรับงานกรีดยาง (ไปใกล้สวนยางก่อน)"); sleep(2); return end
local part = desk.Parent
if part and part:IsA("Attachment") then part = part.Parent end
if part and part:IsA("BasePart") then
setStatus("ไปสมัครงานกรีดยาง...")
arrive((part.CFrame * CFrame.new(0, 0, -3)).Position + Vector3.new(0, 2, 0))
end
if fireproximityprompt then pcall(fireproximityprompt, desk); sleep(1.5)
else setStatus("executor ไม่มี fireproximityprompt: กดสมัครงานเอง"); sleep(2) end
return
end
if LP:GetAttribute("Carrying") ~= nil or heldFish() then setStatus("มือไม่ว่าง (ถือของอยู่)"); sleep(1.5); return end
unequipAll()
local tree, dist = nextRubberTree()
if not tree then setStatus("ยังไม่มีต้นยางว่าง รอ..."); sleep(3); return end
local spot = tapSpot(tree)
setStatus(("เดินไปต้นยาง (%.0f studs)"):format(dist or 0))
local r = hrp()
if r and (r.Position - spot).Magnitude > (TAP.reach or 6) - 1.5 then
local dir = (r.Position - spot) * Vector3.new(1, 0, 1)
local stand = spot + (dir.Magnitude > 0.1 and dir.Unit * 2.5 or Vector3.new(2.5, 0, 0))
if not walkTo(stand, 25) then tappedAt[tree] = os.clock() - (TAP.rest or 480) + 30; return end
end
if not Alive or not Cfg.AutoRubber then return end
stopWalking()
r = hrp()
if r then r.CFrame = CFrame.lookAt(r.Position, Vector3.new(spot.X, r.Position.Y, spot.Z)) end
sleep(0.2 + math.random() * 0.3)
setStatus("กรีดยาง...")
local start = call(RE.RubberJob, "TapStart", tree)
if not okRes(start) then
setStatus("กรีดไม่ได้: " .. keyOf(start)); tappedAt[tree] = os.clock() - (TAP.rest or 480) + 20; sleep(0.8); return
end
Tapping = true
local res
if miniOn() then
local dur = 1.3 + math.random() * 1.9
if not sleep(dur) then return end
if not Tapping or not Cfg.AutoRubber then return end
res = call(RE.RubberJob, "TapFinish", "A", makeKnifeTrace(math.floor((dur - 0.15) * 1000)))
else
if not sleep((TAP.hold or 2.5) + 0.1 + math.random() * 0.4) then return end
if not Tapping or not Cfg.AutoRubber then return end
res = call(RE.RubberJob, "TapFinish")
end
Tapping = false
tappedAt[tree] = os.clock()
if okRes(res) then Stats.taps += 1; setStatus("กรีดสำเร็จ") else setStatus("กรีดไม่ผ่าน: " .. keyOf(res)) end
sleep(0.4 + math.random() * 0.6)
end
local function spearGear()
return findTool(function(t) return tonumber(t:GetAttribute("SpearGear")) ~= nil end)
end
local diveSince = nil
local function surfaceHover(t)
local r = hrp(); if not r then return end
hoverPos = Vector3.new(r.Position.X, 4, r.Position.Z)
diveSince = nil
if t then sleep(t) end
end
local function spearOnce()
if Cfg.MoveMode == 4 then setStatus("เดินปกติไปกลางน้ำไม่ได้ (ไซปู/ฉมวกต้องใช้โหมดอื่น)"); sleep(3); return end
if not (SpearRules and SpearCfg) then setStatus("โหลด SpearRules ไม่ได้"); sleep(3); return end
if heldFish() then surfaceHover(0.3); if not handleHeld() then sleep(1) end; return end
if bucketFull() then
surfaceHover(0.3)
if Cfg.AutoSell then sellFishTrip() else goSafe(); setStatus("ถังเต็ม: เปิด Auto Sell"); sleep(2) end
return
end
if diveSince and os.clock() - diveSince > 12 then surfaceHover(2.5) end
local tool = spearGear()
if not tool then setStatus("ไม่มีปืนฉมวก (SpearGear)"); sleep(2); return end
local g = (SpearCfg.Gear or {})[tonumber(tool:GetAttribute("SpearGear"))] or { range = 5.5, speed = 40, reload = 2, maxKg = 6 }
local maxKg = tonumber(g.maxKg or g.max or g.kg) or 6
local now = workspace:GetServerTimeNow()
local r = hrp(); if not r then return end
local bestSpot, bestFish, bestD
for _, spot in ipairs(CollectionService:GetTagged(SpearCfg.SPOT_TAG or "SpearSpot")) do
if spot:IsA("BasePart") then
local ok, list = pcall(SpearRules.decode, spot:GetAttribute("Fish"), SpearCfg)
for _, f in ipairs(ok and list or {}) do
if (f.kg or 0) <= maxKg then
local okp, x, y, z = pcall(SpearRules.pos, f, now, SpearCfg)
if okp then
local d = (Vector3.new(x, y, z) - r.Position).Magnitude
if not bestD or d < bestD then bestSpot, bestFish, bestD = spot, f, d end
end
end
end
end
end
if not bestFish then goSafe(); setStatus("ไม่เจอปลาในจุดดำน้ำ (ไปเกาะหิน RockIsland)"); sleep(3); return end
local center = Vector3.new(bestFish.hx, math.min(bestFish.hy, -4), bestFish.hz)
local hoverAt = center + Vector3.new(1.5, 0, 1.5)
if (r.Position - hoverAt).Magnitude > 3 then
setStatus("ดำน้ำไปหาปลา...")
arrive(hoverAt, true)
else
hoverPos = hoverAt
end
diveSince = diveSince or os.clock()
equip(function(t) return tonumber(t:GetAttribute("SpearGear")) ~= nil end)
local range, speed = tonumber(g.range) or 5.5, tonumber(g.speed) or 40
local radius = SpearRules.hitRadius and SpearRules.hitRadius(bestFish.kg, SpearCfg) or 1
local t0 = os.clock()
while Alive and Cfg.AutoSpear and os.clock() - t0 < 8 do
r = hrp(); if not r then return end
now = workspace:GetServerTimeNow()
local x, y, z = SpearRules.pos(bestFish, now, SpearCfg)
local aim = Vector3.new(x, y, z)
local origin = r.Position
for _ = 1, 3 do
local tt = (aim - origin).Magnitude / speed
x, y, z = SpearRules.pos(bestFish, now + tt, SpearCfg)
aim = Vector3.new(x, y, z)
end
local dir = (aim - origin)
if dir.Magnitude > 0.1 and dir.Magnitude <= range - 0.3 then
dir = dir.Unit
origin = origin + dir * 1.5
local okS, hit = pcall(SpearRules.shot, bestFish, now, origin.X, origin.Y, origin.Z, dir.X, dir.Y, dir.Z, range, speed, radius, SpearCfg)
if okS and hit then
setStatus("ยิงฉมวก!")
local res = call(RE.SpearFire, bestSpot:GetAttribute("SpotId"), bestFish.id, now,
origin.X, origin.Y, origin.Z, dir.X, dir.Y, dir.Z)
if type(res) == "table" and res.key == "SPEAR_HIT" then
local pull = tonumber(res.data and res.data.pull) or 2
sleep(pull + 0.2)
for _ = 1, 4 do
local land = call(RE.SpearLand, nil)
if okRes(land) then Stats.spear += 1; break end
local k = keyOf(land)
if k ~= "SPEAR_PULLING" and k ~= "HELD_BUSY" then break end
sleep(0.4)
end
end
sleep(tonumber(g.reload) or 2.5)
return
end
end
task.wait(0.05)
end
end
local function myPlot()
local map = workspace:FindFirstChild("Map")
local plots = map and map:FindFirstChild("Plots")
if not plots then return nil end
for _, p in ipairs(plots:GetChildren()) do
local a = p:FindFirstChild("Anchor")
if a and a:IsA("BasePart") and a:GetAttribute("OwnerUserId") == LP.UserId then return p, a end
end
return nil
end
local function cageFeedPass()
local plot, anchor = myPlot()
if not plot then setStatus("หาแพของเราไม่เจอ"); return end
local plotIndex = anchor:GetAttribute("PlotIndex") or tonumber(plot.Name:match("(%d+)$")) or LP:GetAttribute("PlotIndex")
local raft = plot:FindFirstChild("Raft") or plot
local now = workspace:GetServerTimeNow()
local todo = {}
for i = 1, 10 do
local fish = anchor:GetAttribute("CageFish_" .. i)
if type(fish) == "string" and fish ~= "" then
local fed = anchor:GetAttribute("CageFish_Fed" .. i) or anchor:GetAttribute("CageFish_Fed_" .. i)
local t = fed and tonumber(tostring(fed):match("^([%d%.]+)|"))
if not t or now - t >= 182 then
local v = raft:GetAttribute("Marker_CageCenter_" .. i) or plot:GetAttribute("Marker_CageCenter_" .. i) or Vector3.new(10, 0, -3)
table.insert(todo, { i = i, pos = (anchor.CFrame * CFrame.new(v)).Position + Vector3.new(0, 4, 0) })
end
end
end
if #todo == 0 then return end
if (tonumber(LP:GetAttribute("FeedScoops")) or 0) < 1 then
if Cfg.CageBuyFeed and goFishMarket() then call(RE.ShopBuy, "fish_market", "feed_bag"); sleep(0.5) end
if (tonumber(LP:GetAttribute("FeedScoops")) or 0) < 1 then return end
end
for _, c in ipairs(todo) do
if not Alive or (tonumber(LP:GetAttribute("FeedScoops")) or 0) < 1 then break end
setStatus("ให้อาหารกระชัง " .. c.i)
arrive(c.pos)
local res = call(RE.FeedCage, plotIndex, c.i)
if okRes(res) then Stats.fed += 1 end
sleep(2.1)
end
end
local function gardenPass()
local plot = myPlot()
local raft = plot and (plot:FindFirstChild("Raft") or plot)
local garden = raft and raft:FindFirstChild("Garden", true)
if not (garden and garden:GetAttribute("OwnerUserId") == LP.UserId) then setStatus("หาสวนผักของเราไม่เจอ"); return end
local spotsF = garden:FindFirstChild("Spots"); if not spotsF then return end
local snap = call(RE.GardenAction, "Get")
local seeds = (okRes(snap) and type(snap.data) == "table" and snap.data.seeds) or {}
local want = GARDEN_PLANTS[Cfg.GardenSeedIdx] or GARDEN_PLANTS[1]
local harvested = false
local n = tonumber(garden:GetAttribute("Spots")) or #spotsF:GetChildren()
for i = 1, n do
if not Alive then return end
local sp = spotsF:FindFirstChild("Spot_" .. i)
if sp then
local stage = sp:GetAttribute("Stage")
local act
if stage == "Stage3" then act = "Harvest"
elseif stage == "Old" then act = "Uproot"
elseif stage == nil then act = "Plant" end
if act then
local p = posOf(sp)
local r = hrp()
if p and r and (r.Position - p).Magnitude > 7 then arrive(p + Vector3.new(0, 3, 2)) end
if act == "Plant" then
local seed = (seeds[want] or 0) > 0 and want or nil
if not seed then for id, c in pairs(seeds) do if (tonumber(c) or 0) > 0 then seed = id; break end end end
if not seed and Cfg.GardenBuySeed then
if okRes(call(RE.GardenAction, "MenuBuy", want, 1)) then seed = want; seeds[want] = 1 end
end
if seed then
setStatus("ปลูก " .. seed)
if okRes(call(RE.GardenAction, "Plant", i, seed)) then seeds[seed] = (seeds[seed] or 1) - 1 end
end
else
setStatus((act == "Harvest" and "เก็บผัก " or "ถอนต้นแก่ ") .. i)
if okRes(call(RE.GardenAction, act, i)) and act == "Harvest" then harvested = true; Stats.harvest += 1 end
end
sleep(0.35)
end
end
end
local full = (tonumber(LP:GetAttribute("VegFullUntil")) or 0) > workspace:GetServerTimeNow()
if Cfg.GardenSell and harvested and not full then
local map = workspace:FindFirstChild("Map")
local buyer = map and map:FindFirstChild("GardenBuyer")
local pr = buyer and buyer:FindFirstChild("GardenBuyerPrompt", true)
local p = posOf(pr and pr.Parent) or posOf(buyer)
if p then
setStatus("ไปขายผัก...")
arrive(p + Vector3.new(0, 3, 3))
local res = call(RE.GardenAction, "Sell", nil)
if okRes(res) then Stats.sold += 1 end
end
end
end
local function claimsPass()
local function tryClaim(tag, remote, ...)
local r = call(remote, ...)
dbg("claim " .. tag, r)
if okRes(r) then Stats.claims += 1 end
sleep(0.4)
return r
end
local d = call(RE.DailyAction, "Get")
dbg("Daily Get", d)
local dd = okRes(d) and d.data or (type(d) == "table" and d.data)
if type(dd) == "table" and dd.enabled ~= false then
if dd.login and not dd.login.claimedToday and (tonumber(dd.login.gap) or 0) == 0 then
tryClaim("Daily", RE.DailyAction, "Claim")
end
if dd.play and dd.play.ready and not dd.play.done then
tryClaim("Play", RE.DailyAction, "ClaimPlay")
end
if dd.group and not dd.group.got and not Cfg._noGroup then
local gr = tryClaim("Group", RE.DailyAction, "GroupClaim")
if type(gr) == "table" and gr.key == "GROUP_NOT_MEMBER" then Cfg._noGroup = true end
end
end
local q = call(RE.QuestAction, "Get")
dbg("Quest Get", q)
local qd = type(q) == "table" and q.data
if type(qd) == "table" then
for i, e in ipairs(qd.list or {}) do
if type(e) == "table" and e.done and not e.claimed then tryClaim("Quest" .. i, RE.QuestAction, "Claim", i) end
end
if type(qd.bonus) == "table" and qd.bonus.ready and not qd.bonus.claimed then
tryClaim("QuestBonus", RE.QuestAction, "Claim", "bonus")
end
if type(qd.week) == "table" and qd.week.done and not qd.week.claimed then
tryClaim("QuestWeek", RE.QuestAction, "Claim", "week")
end
end
local m = call(RE.MailAction, "List")
dbg("Mail List", m)
if type(m) == "table" then
for _, l in ipairs(m.letters or (type(m.data) == "table" and m.data.letters) or {}) do
if type(l) == "table" and type(l.items) == "table" and #l.items > 0 and not l.claimed then
tryClaim("MailAll", RE.MailAction, "ClaimAll")
break
end
end
end
if os.clock() - (Cfg._fbLast or -1e9) > 600 then
Cfg._fbLast = os.clock()
local fb = call(RE.FishBookAction, "Get")
local claimed = (okRes(fb) and type(fb.data) == "table" and type(fb.data.Claimed) == "table") and fb.data.Claimed or {}
local ready = nil
if FishBookRules and FishBookRules.readyToClaim and okRes(fb) then
local ok, r = pcall(FishBookRules.readyToClaim, fb.data)
if ok and type(r) == "table" then ready = r end
end
local ids = ready and {} or { "Zone_RaftHole", "Zone_OpenSea", "Zone_Mangrove", "Zone_RockIsland", "Zone_DeepSea",
"Zone_KohTapu", "AllGold", "AllRainbow", "AllCrabs", "AllReleased" }
if ready then for id in pairs(ready) do table.insert(ids, id) end end
for _, id in ipairs(ids) do
if not claimed[id] then tryClaim("FishBook " .. id, RE.FishBookAction, "Claim", id) end
end
end
setStatus(("รับรางวัลแล้วรวม %d ครั้ง"):format(Stats.claims))
end
local function upgradePass()
local s = getState(); if not s then dbg("Upgrade GetState", "nil"); return end
local cost = tonumber(s.nextCost)
local lv, maxLv = tonumber(s.raftLevel) or 0, tonumber(s.maxOpenLevel) or 5
dbg("Upgrade state", { lv = lv, maxLv = maxLv, cost = cost, money = money(), help = s.nextHelp })
if cost and lv < maxLv and (money() >= cost or s.nextHelp == true) then
setStatus("อัปเกรดแพ → Lv" .. (lv + 1))
local r = call(RE.UpgradeRaft)
dbg("UpgradeRaft", r)
if okRes(r) then Stats.upgrades += 1 end
else
setStatus(("แพ Lv%d: ยังอัปไม่ได้ (ต้องใช้ ฿%s)"):format(lv, tostring(cost or "?")))
end
end
local function rebirthCheck()
local st = call(RE.Rebirth, "State")
dbg("Rebirth State", st)
local d = okRes(st) and st.data
if type(d) ~= "table" or not d.enabled or not d.ready then return end
setStatus("กำลังจุติ (Rebirth " .. tostring(d.next or "?") .. ")...")
if okRes(call(RE.Rebirth, "Do", d.n)) then Stats.rebirth += 1 end
end
Cfg._GIST = "https://gist.githubusercontent.com/gustskwc-boop/461aaa7b02b8bf22c51e8036693a44ca/raw/Native%20Southerner.lua"
Cfg._prepHop = function(best)
local mode
for _, k in ipairs(MAIN_MODES) do if Cfg[k] then mode = k end end
pcall(function()
if writefile then writefile("shawtyX_resume.json", game:GetService("HttpService"):JSONEncode({ mode = mode, t = os.time(), job = best and best.job, n = best and best.n })) end
end)
if not Cfg.HopReexec then return true end
if Cfg._RJ then return Cfg._RJ.queue() end
local q = queue_on_teleport or (syn and syn.queue_on_teleport) or (fluxus and fluxus.queue_on_teleport)
if not q then dbg("hop", "no queue_on_teleport"); return false end
local code = "repeat task.wait() until game:IsLoaded() task.wait(2) "
.. "local ok,src=pcall(function() if isfile and readfile and isfile('AutoFarm_shawtyX.lua') then return readfile('AutoFarm_shawtyX.lua') end return game:HttpGet('" .. Cfg._GIST .. "') end) "
.. "if ok and src then local f=loadstring(src) if f then f() end end"
local ok = pcall(q, code)
return ok
end
Cfg._callT = function(sec, rem, ...)
local args, done, res = table.pack(...), false, nil
task.spawn(function() res = call(rem, table.unpack(args, 1, args.n)); done = true end)
local t = os.clock()
while not done and os.clock() - t < sec do task.wait(0.1) end
return done and res or nil, done
end
Cfg._hopLog = function(tag, v)
dbg(tag, v)
if not appendfile then return end
local j = Cfg._enc(v)
pcall(function() if isfile and writefile and not isfile("shawtyX_hop.txt") then writefile("shawtyX_hop.txt", "") end end)
pcall(appendfile, "shawtyX_hop.txt", os.date("%m-%d %H:%M:%S") .. "  " .. tag .. ": " .. (j or "?") .. "\n")
end
Cfg._gameRows = function()
local l = {}
local res, answered = Cfg._callT(8, RE.ServerHop, "List", { c = nil })
if okRes(res) and type(res.data) == "table" then
for _, row in ipairs(res.data.rows or {}) do
table.insert(l, { n = tonumber(row.n) or 99, max = tonumber(row.max) or 0, here = row.here, job = row.job, ping = tonumber(row.ping) })
end
end
return l, answered and keyOf(res) or "timeout"
end
Cfg._webRows = function()
local l = {}
local okH, body = pcall(function()
return game:HttpGet(("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100"):format(game.PlaceId))
end)
if okH and type(body) == "string" then
local okJ, d = pcall(function() return game:GetService("HttpService"):JSONDecode(body) end)
for _, sv in ipairs(okJ and type(d) == "table" and type(d.data) == "table" and d.data or {}) do
table.insert(l, { n = tonumber(sv.playing) or 99, max = tonumber(sv.maxPlayers) or 0, here = sv.id == game.JobId, job = sv.id, ping = tonumber(sv.ping) })
end
end
return l, okH and "ok" or tostring(body):sub(1, 80)
end
Cfg._hopRows = function()
local l = Cfg._webRows()
if #l > 0 then return l, "web" end
return Cfg._gameRows(), "game"
end
Cfg._hopPick = function(rows)
local seen = {}
pcall(function()
for id, t in pairs(game:GetService("HttpService"):JSONDecode(readfile("shawtyX_hopseen.json"))) do
if os.time() - (tonumber(t) or 0) < 900 then seen[id] = t end
end
end)
local low, c = nil, {}
local function scan(skipSeen)
low, c = nil, {}
for _, row in ipairs(rows) do
if not row.here and row.job and row.job ~= game.JobId and row.n > 0 and row.n < row.max and not (skipSeen and seen[row.job]) then
if not low or row.n < low then low, c = row.n, { row } elseif row.n == low then table.insert(c, row) end
end
end
end
scan(true)
if not low then scan(false) end
if not low then return nil, seen end
table.sort(c, function(x, y) return (x.ping or 999) < (y.ping or 999) end)
return c[math.random(1, math.max(1, math.min(#c, math.ceil(#c * 0.6))))], seen
end
local function serverHop(why)
if Cfg._hopAt and os.clock() - Cfg._hopAt < 30 then return false end
Cfg._hopAt = os.clock()
setStatus("กำลังหาเซิร์ฟคนน้อยที่สุด...")
local rows, via = Cfg._hopRows()
local here = #Players:GetPlayers()
local best, seen = Cfg._hopPick(rows)
if not best or (why == "crowd" and best.n + 1 >= here) then
setStatus(best and ("อยู่เซิร์ฟคนน้อยสุดแล้ว (ที่นี่ %d คน · เซิร์ฟอื่นน้อยสุด %d คน)"):format(here, best.n) or "ดึงรายชื่อเซิร์ฟไม่ได้ ลองใหม่อีกครั้งภายหลัง")
return false
end
local queued = Cfg._prepHop(best)
setStatus(("ย้ายไปเซิร์ฟที่มี %d คน%s"):format(best.n, queued and "" or " · ตัวรันไม่รองรับรันต่ออัตโนมัติ"))
pcall(function()
seen[game.JobId], seen[best.job] = os.time(), os.time()
writefile("shawtyX_hopseen.json", game:GetService("HttpService"):JSONEncode(seen))
end)
local r = Cfg._callT(10, RE.ServerHop, "Go", best.job)
local ok, key, how = okRes(r), keyOf(r), "game"
if not ok then
local okT, err = pcall(function() game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, best.job, LP) end)
ok, how = okT, "teleport"
if not okT then key = tostring(err) end
end
Cfg._hopLog("go", { why = why, list = via, want = best.n, job = best.job:sub(1, 8), here = here, how = how, ok = ok, key = key, queued = queued })
if not ok then pcall(function() if delfile then delfile("shawtyX_resume.json") end end) end
return ok
end
Cfg._serverHop = serverHop
table.insert(Threads, task.spawn(function()
local since
while Alive do
task.wait(4)
if Cfg.AutoHopCrowd and #Players:GetPlayers() >= (tonumber(Cfg.HopAt) or 6) and os.clock() > (Cfg._hopQuiet or 0) then
since = since or os.clock()
local vh = Cfg._VH
local boat = vh and vh.myBoat and vh.myBoat()
local busy = heldFish() ~= nil or LP:GetAttribute("Carrying") ~= nil or (tonumber(LP:GetAttribute("BasketCount")) or 0) > 0
or (boat ~= nil and (tonumber(boat:GetAttribute("CrateFish")) or 0) > 0 and Cfg.AutoSea)
if not busy or os.clock() - since > 360 then
if busy then setStatus("รอนานแล้ว ย้ายเซิร์ฟเลย") end
if serverHop("crowd") then task.wait(25) else Cfg._hopQuiet = os.clock() + 60 end
since = nil
elseif os.clock() - since < 5 then
setStatus(("คนครบ %d แล้ว รอขายของก่อนค่อยย้ายเซิร์ฟ"):format(#Players:GetPlayers()))
end
else
since = nil
end
end
end))
local Side = {
{ key = "AutoClaims",      every = 120, last = -math.huge, fn = claimsPass,   moves = false },
{ key = "AutoUpgradeRaft", every = 60,  last = -math.huge, fn = upgradePass,  moves = false },
{ key = "AutoRebirth",     every = 30,  last = -math.huge, fn = rebirthCheck, moves = false },
{ key = "AutoCageFeed",    every = 75,  last = -math.huge, fn = cageFeedPass, moves = true },
{ key = "AutoGarden",      every = 90,  last = -math.huge, fn = gardenPass,   moves = true },
}
local function runSideTasks()
local home
for _, t in ipairs(Side) do
if Alive and Cfg[t.key] and os.clock() - t.last >= t.every and not (t.moves and Cfg._onBoat) then
t.last = os.clock()
if t.moves and not home then
local r = hrp()
home = (hoverPos and LastSafeCF and LastSafeCF.Position) or (r and r.Position)
stopHover()
end
local ok, err = pcall(t.fn)
if not ok then setStatus("error(" .. t.key .. "): " .. tostring(err)) end
end
end
if home and Alive then
local r = hrp()
if r and (r.Position - home).Magnitude > 6 then setStatus("กลับจุดเดิม..."); travelTo(home) end
end
end
Cfg.SeaSpot, Cfg.SeaReset, Cfg.SeaRefuel, Cfg.SeaTow = 1, true, true, true
Cfg.AutoBuyBoat, Cfg.BoatKeepMoney = false, 20000
Cfg.DurType, Cfg.DurPrefer, Cfg.DurDodge, Cfg.DurStopQuota, Cfg.AutoCuff = 1, true, true, false, true
Cfg.DurAvoid, Cfg.CopAvoid = 85, 90
Cfg.BikeGhost, Cfg.BikeSpeed = true, 58
Cfg._initVH = function()
local VH = { thr = 0, str = 0, seat = nil, failN = 0, aimI = 1, log = {} }
Cfg._VH = VH
local UID = LP.UserId
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function num(x, d) return tonumber(x) or d end
VH.on = function() return Alive and (Cfg.AutoSea or Cfg.AutoDurian or VH.manual) and true or false end
track(RunService.Stepped:Connect(function()
local s = VH.seat
if not s then return end
local h = hum()
if h and h.SeatPart == s then
s.ThrottleFloat = VH.thr
s.SteerFloat = VH.str
end
end))
VH.colOff, VH.ghostUntil = {}, 0
VH.restoreCol = function()
VH.ghostUntil = 0
for q in pairs(VH.colOff) do if q.Parent then pcall(function() q.CanCollide = true end) end end
table.clear(VH.colOff)
local c, h = char(), hum()
if c and h then
for _, n in ipairs({ "HumanoidRootPart", "UpperTorso", "LowerTorso", "Torso", "Head" }) do
local q = c:FindFirstChild(n)
if q and q:IsA("BasePart") then q.CanCollide = true end
end
end
end
track(RunService.Stepped:Connect(function()
if VH.ghostUntil == 0 then return end
if os.clock() > VH.ghostUntil then VH.restoreCol(); return end
local h = hum()
local seated = h and h.SeatPart ~= nil
local set = { VH.ghostCar }
if seated then table.insert(set, char()) end
for _, c in ipairs(set) do
for _, q in ipairs(c:GetDescendants()) do
if q:IsA("BasePart") and q.CanCollide then VH.colOff[q] = true; q.CanCollide = false end
end
end
end))
VH.ghost = function(m, sec) VH.ghostCar = m; VH.ghostUntil = os.clock() + (sec or 0.3) end
table.insert(Threads, task.spawn(function()
while Alive do
local r, h = hrp(), hum()
if r and h and h.Health > 0 and (Cfg._onBoat or VH.lastFloor) and not Cfg.AutoSpear then
if not h.SeatPart and r.Position.Y > 1 and h.FloorMaterial ~= Enum.Material.Air and h.FloorMaterial ~= Enum.Material.Water then
VH.lastFloor = r.Position
elseif not h.SeatPart and r.Position.Y < -8 and VH.lastFloor then
dbg("fell", { below = (function() local p = RaycastParams.new(); p.FilterDescendantsInstances = { char() }; p.FilterType = Enum.RaycastFilterType.Exclude; local q = workspace:Raycast(VH.lastFloor + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), p); return q and (q.Instance:GetFullName():sub(-60) .. " col=" .. tostring(q.Instance.CanCollide)) or "nothing" end)(), col = r.CanCollide, floor = tostring(VH.lastFloor), y = math.floor(r.Position.Y), x = math.floor(r.Position.X), z = math.floor(r.Position.Z) })
VH.restoreCol()
r.AssemblyLinearVelocity = Vector3.zero
r.CFrame = CFrame.new(VH.lastFloor + Vector3.new(0, 4, 0))
end
end
task.wait(0.15)
end
end))
VH.release = function()
VH.restoreCol()
local s = VH.seat
VH.thr, VH.str, VH.seat = 0, 0, nil
if s and s.Parent then pcall(function() s.ThrottleFloat = 0; s.SteerFloat = 0 end) end
end
VH.stop = function()
VH.release()
Cfg._onBoat = false
if CurCast then task.spawn(call, RE.CancelCast) end
resetCast()
stopWalking()
end
local function vehicles() return workspace:FindFirstChild("Vehicles") end
VH.myBoat = function()
local f = vehicles()
local b = f and f:FindFirstChild("Boat_" .. UID)
if b and b:IsA("Model") and b.PrimaryPart and b:GetAttribute("Sunk") == nil then return b end
return nil
end
local function basketOf(m)
local a = m:FindFirstChild("CargoBasket", true)
return a and a:IsA("Attachment") and a or nil
end
VH.myBike = function()
local f = vehicles()
for _, m in ipairs(f and f:GetChildren() or {}) do
if m:IsA("Model") and m:GetAttribute("OwnerUserId") == UID and m:GetAttribute("Sunk") == nil and m.PrimaryPart and basketOf(m) then return m end
end
return nil
end
VH.seatOf = function(m)
local s = m:FindFirstChild("DriverSeat", true) or m:FindFirstChild("Seat", true)
if s and s:IsA("VehicleSeat") then return s end
return m:FindFirstChildWhichIsA("VehicleSeat", true)
end
VH.seated = function(m)
local h = hum()
return h ~= nil and h.SeatPart ~= nil and m ~= nil and h.SeatPart:IsDescendantOf(m)
end
local deckParams = RaycastParams.new()
deckParams.FilterType = Enum.RaycastFilterType.Include
VH.aboard = function(m)
if not m then return false end
if VH.seated(m) then return true end
local r, h = hrp(), hum()
if not (r and h) or isSwimming(h) then return false end
deckParams.FilterDescendantsInstances = { m }
return workspace:Raycast(r.Position, Vector3.new(0, -9, 0), deckParams) ~= nil
end
VH.fuelShare = function(m)
local f, c = tonumber(m:GetAttribute("Fuel")), tonumber(m:GetAttribute("FuelCapacity"))
if not (f and c and c > 0) then return 1 end
return f / c
end
local rankMod = safeRequire(Shared:FindFirstChild("BoatRank"))
VH.rank = function(level)
if rankMod and rankMod.of then
local ok, v = pcall(rankMod.of, level)
if ok and tonumber(v) then return tonumber(v) end
end
return level == 5 and 1 or num(level, 1)
end
VH.bestLevel = function()
local best = 1
for i in tostring(LP:GetAttribute("BoatsOwned") or ""):gmatch("%d+") do
local n = tonumber(i)
if n and n <= 4 and n > best then best = n end
end
if best == 1 and LP:GetAttribute("BoatsOwned") == nil then best = num(LP:GetAttribute("BoatLevel"), 1) end
return best
end
VH.plot = function()
local map = workspace:FindFirstChild("Map")
local plots = map and map:FindFirstChild("Plots")
for _, v in ipairs(plots and plots:GetChildren() or {}) do
local a = v:FindFirstChild("Anchor")
if a and a:IsA("BasePart") and a:GetAttribute("OwnerUserId") == UID then return v, a end
end
return nil
end
local postMod = safeRequire(Shared:FindFirstChild("VehiclePosts"))
VH.postPos = function(kind)
local plot, anchor = VH.plot()
if postMod and plot then
local ok, p = pcall(function()
local post = postMod.find(plot, kind)
local at = postMod.promptAt(post)
return at and at.WorldPosition or (post and post:GetPivot().Position)
end)
if ok and p then return p end
end
local d = LP:GetAttribute(kind .. "Dock")
if typeof(d) == "Vector3" then return d end
return anchor and anchor.Position or nil
end
local seeParams = RaycastParams.new()
seeParams.FilterType = Enum.RaycastFilterType.Exclude
seeParams.IgnoreWater = true
seeParams.RespectCanCollide = true
local function openLine(a, b)
seeParams.FilterDescendantsInstances = { char(), workspace:FindFirstChild("Vehicles") }
local d = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
if d.Magnitude < 1 then return true end
local side = Vector3.new(-d.Unit.Z, 0, d.Unit.X)
for _, k in ipairs({ -1.1, 1.1 }) do
if workspace:Raycast(a + side * k, d, seeParams) then return false end
end
return true
end
local function hasGap(a, b)
seeParams.FilterDescendantsInstances = { char(), workspace:FindFirstChild("Vehicles") }
local function floorAt(x, z)
local hit = workspace:Raycast(Vector3.new(x, a.Y + 1, z), Vector3.new(0, -9, 0), seeParams)
return hit ~= nil and hit.Position.Y > 0.3
end
local v = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
if v.Magnitude < 5 then return false end
local u, miss = v.Unit, 0
for s = 1.5, v.Magnitude - (floorAt(b.X, b.Z) and 1.5 or 14), 1.5 do
if floorAt(a.X + u.X * s, a.Z + u.Z * s) then miss = 0 else miss += 1 end
if miss >= 2 then return true end
end
return false
end
local function footPath(from, to)
local path = PathfindingService:CreatePath({ AgentRadius = 1.6, AgentHeight = 5, AgentCanJump = true, AgentCanClimb = true,
WaypointSpacing = 6, Costs = { Water = math.huge } })
local ok = pcall(function() path:ComputeAsync(from, to) end)
local w = ok and path.Status == Enum.PathStatus.Success and path:GetWaypoints() or nil
for _, q in ipairs(w or {}) do if q.Position.Y < 0.3 then return nil end end
return w
end
local function walkPlan(from, to)
local w = footPath(from, to)
if w then return w end
local l = {}
for _, rad in ipairs({ 4, 8, 12, 17, 23 }) do
for k = 0, 11 do
local a = k * math.pi / 6
local x, z = to.X + math.cos(a) * rad, to.Z + math.sin(a) * rad
local y = surfaceY(x, z, from.Y - 50)
if y and math.abs(y + 3 - from.Y) < 5 and not isWaterBelow(Vector3.new(x, y + 3, z)) then
table.insert(l, { p = Vector3.new(x, y + 1, z), d = rad + flat(Vector3.new(x, 0, z) - from).Magnitude * 0.05 })
end
end
end
table.sort(l, function(a, b) return a.d < b.d end)
for i = 1, math.min(#l, 10) do
w = footPath(from, l[i].p)
if w then return w end
end
return nil
end
VH.approach = function(target, range, secs)
local t0, last, lastT = os.clock(), nil, os.clock()
local plan, idx, planFor, nextPlan, stuck = nil, 1, nil, 0, 0
local done = false
while VH.on() and os.clock() - t0 < (secs or 12) do
local h, r = hum(), hrp()
if not (h and r) or h.Health <= 0 then break end
local p = target
if type(target) == "function" then p = target() end
if not p then break end
if (p - r.Position).Magnitude <= range then h:MoveTo(r.Position); done = true; break end
local gap = not isSwimming(h) and hasGap(r.Position, p)
local direct = (openLine(r.Position, p) and not gap) or isSwimming(h)
if direct then
plan = nil
elseif os.clock() >= nextPlan and (not plan or idx > #plan or flat(planFor - p).Magnitude > 8) then
nextPlan = os.clock() + 0.8
plan, idx, planFor = walkPlan(r.Position, p), 2, p
lastT = os.clock()
if not plan and gap then
dbg("gap", { to = ("%d,%d"):format(p.X, p.Z) })
VH.go(p + Vector3.new(0, 2, 0))
end
end
local go = p
if plan then
while plan[idx] and flat(plan[idx].Position - r.Position).Magnitude < 2.5 do idx += 1 end
if plan[idx] then
go = plan[idx].Position
if plan[idx].Action == Enum.PathWaypointAction.Jump then h.Jump = true end
end
end
h:MoveTo(go)
if not last or (r.Position - last).Magnitude > 0.8 then
last, lastT = r.Position, os.clock()
elseif os.clock() - lastT > 0.7 then
h.Jump = true
lastT = os.clock()
stuck += 1
plan, nextPlan = nil, 0
if stuck >= 3 and Cfg.GhostWalk then
stuck = 0
Cfg._ghostNow = true
task.delay(1.2, function() Cfg._ghostNow = false end)
end
end
task.wait(0.08)
end
return done
end
local function held()
local c = char(); if not c then return "no character" end
for _, a in ipairs({ "Cuffed", "GunKnocked", "DownStumble", "SeatTumble", "ArrestAnim" }) do
local v = c:GetAttribute(a)
if v ~= nil and v ~= false then return a end
end
if LP:GetAttribute("Jailed") == true then return "Jailed" end
return nil
end
VH.held = held
VH.go = function(goal)
local r = hrp(); if not r then return false end
local t = os.clock()
while Alive and moveLockReason() and os.clock() - t < 3 do task.wait(0.05) end
r = hrp(); if not r then return false end
if (goal - r.Position).Magnitude > 170 then return arrive(goal) end
local ok = false
for k = 1, 3 do
if not VH.on() then break end
hoverPos = nil
traveling, Cfg._moveBusy = true, true
local okP, res = pcall(smoothTo, goal)
traveling, Cfg._moveBusy = false, false
if not okP then dbg("go error", tostring(res)) end
local t1 = os.clock()
while Alive and os.clock() - t1 < 0.5 do task.wait(0.05) end
r = hrp(); if not r then return false end
ok = flat(goal - r.Position).Magnitude < 8
if ok then break end
dbg("go", { try = k, left = math.floor((goal - r.Position).Magnitude), mode = Cfg.MoveMode, lock = moveLockReason() })
sleep(1)
end
return ok
end
VH.mount = function(m)
local seat = VH.seatOf(m)
if not seat then return false end
if VH.unpin then VH.unpin(); VH.unpin = nil end
for _ = 1, 6 do
if not VH.on() then return false end
local h, r = hum(), hrp()
if not (h and r) or h.Health <= 0 then return false end
if h.SeatPart == seat then return true end
local why = held()
if why == "Cuffed" or why == "Jailed" or why == "ArrestAnim" then return false end
if char():FindFirstChildOfClass("Tool") then h:UnequipTools(); sleep(0.12) end
if (seat.Position - r.Position).Magnitude > 12.5 then
if not VH.approach(function() return seat.Parent and seat.Position or nil end, 11, 8) and seat.Parent
and hrp() and (seat.Position - hrp().Position).Magnitude < 120 and not basketOf(m) then
VH.go(seat.Position + Vector3.new(0, 3, 0))
end
end
local res = call("VehicleMount", seat)
local t = os.clock()
while Alive and os.clock() - t < (okRes(res) and 1.2 or 0.35) do
h = hum()
if h and h.SeatPart == seat then sleep(0.1); return true end
task.wait(0.03)
end
r = hrp()
dbg("mount", { key = type(res) == "table" and tostring(res.key) or tostring(res), dist = r and math.floor((seat.Position - r.Position).Magnitude) or -1,
held = held(), carrying = LP:GetAttribute("Carrying"), used = seat.Occupant ~= nil })
VH.approach(function() return seat.Parent and seat.Position or nil end, 6, 2)
end
return false
end
VH.brake = function(m, secs)
local root = m.PrimaryPart
local t = os.clock()
while Alive and root and root.Parent and VH.seated(m) and os.clock() - t < (secs or 6) do
local look = flat(root.CFrame.LookVector)
local v = look.Magnitude > 0.01 and flat(root.AssemblyLinearVelocity):Dot(look.Unit) or 0
if math.abs(v) < 2 then break end
VH.seat = VH.seatOf(m)
VH.str = 0
VH.thr = v > 0 and -1 or 1
task.wait()
end
VH.thr, VH.str = 0, 0
end
VH.dismount = function(m)
local h = hum(); if not h then return false end
if not h.SeatPart then VH.release(); return true end
if m then VH.brake(m) end
VH.release()
if m and basketOf(m) and m.PrimaryPart then
local root, cf, t0 = m.PrimaryPart, m.PrimaryPart.CFrame, os.clock()
local c1
local function fin()
if c1 then c1:Disconnect(); c1 = nil end
VH.restoreCol()
end
VH.unpin = fin
c1 = track(RunService.Stepped:Connect(function()
if not root.Parent or os.clock() - t0 > 3 then fin(); return end
VH.ghost(m, 0.2)
root.CFrame = cf
root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
local h1, r1 = hum(), hrp()
if h1 and r1 and not h1.SeatPart then
local v1 = r1.AssemblyLinearVelocity
if flat(v1).Magnitude > 18 or v1.Y > 12 then
local f = flat(v1)
r1.AssemblyLinearVelocity = (f.Magnitude > 16 and f.Unit * 16 or f) + Vector3.new(0, math.min(v1.Y, 5), 0)
end
r1.AssemblyAngularVelocity = Vector3.zero
if os.clock() - t0 > 0.5 and flat(r1.Position - root.Position).Magnitude > 5.5 then fin() end
end
end))
end
for i = 1, 4 do
h = hum()
if not h or not h.SeatPart then break end
local rem = R("VehicleControl")
if rem and i <= 2 then rem:FireServer("Exit") else h.Jump = true end
local t = os.clock()
while Alive and os.clock() - t < 1.3 do
h = hum()
if not h or not h.SeatPart then break end
task.wait(0.05)
end
end
local tw = os.clock()
while Alive and os.clock() - tw < 1.5 do
local r2 = hrp()
if os.clock() - tw > 0.25 and r2 and r2.AssemblyLinearVelocity.Magnitude < 2 then break end
task.wait(0.05)
end
h = hum()
return h ~= nil and h.SeatPart == nil
end
local dryParams = RaycastParams.new()
dryParams.FilterType = Enum.RaycastFilterType.Exclude
dryParams.IgnoreWater = true
dryParams.RespectCanCollide = true
VH.dryLand = function(p)
dryParams.FilterDescendantsInstances = { char(), workspace:FindFirstChild("Vehicles") }
local best, bd
local function try(x, z)
local hit = workspace:Raycast(Vector3.new(x, 12, z), Vector3.new(0, -11, 0), dryParams)
if not hit or hit.Position.Y < 1.8 or hit.Position.Y > 6 or hit.Normal.Y < 0.8 then return end
local q = hit.Position + Vector3.new(0, 3.2, 0)
local d = flat(q - p).Magnitude
if not bd or d < bd then best, bd = q, d end
end
local post = VH.postPos("Boat")
if post then
for _, rad in ipairs({ 2, 6, 11, 17, 24 }) do
for k = 0, 7 do try(post.X + math.cos(k * math.pi / 4) * rad, post.Z + math.sin(k * math.pi / 4) * rad) end
end
end
for _, h in ipairs({ { 0, -25 }, { 418, -20 } }) do try(math.clamp(p.X, h[1] - 37, h[1] + 37), math.clamp(p.Z, h[2] - 22, h[2] + 22)) end
for _, rad in ipairs({ 6, 12, 20, 30 }) do
for k = 0, 11 do try(p.X + math.cos(k * math.pi / 6) * rad, p.Z + math.sin(k * math.pi / 6) * rad) end
end
return best, bd
end
table.insert(Threads, task.spawn(function()
local wet = 0
while Alive do
task.wait(0.25)
local h, r = hum(), hrp()
local inSea = h and r and h.Health > 0 and not h.SeatPart and not hoverPos and (isSwimming(h) or (r.Position.Y < 2.2 and h.FloorMaterial == Enum.Material.Air))
if inSea and (Cfg.AutoSea or Cfg.AutoDurian) and not traveling then wet += 0.25 else wet = 0 end
if wet >= 3.5 then
wet = 0
local ok, q, dd = pcall(VH.dryLand, r.Position)
dbg("sea rescue", { at = ("%d,%d,%d"):format(r.Position.X, r.Position.Y, r.Position.Z), to = ok and q and ("%d,%d,%d"):format(q.X, q.Y, q.Z) or tostring(q), d = ok and dd and math.floor(dd) or nil })
if ok and q and dd < 165 then VH.go(q); h:MoveTo(q) end
end
end
end))
local waterMod = safeRequire(Shared:FindFirstChild("Water"))
local function seaY(p)
if waterMod and waterMod.getHeight then
local ok, y = pcall(waterMod.getHeight, p.X, p.Z)
if ok and tonumber(y) then return y end
end
return p.Y
end
local probe = RaycastParams.new()
probe.FilterType = Enum.RaycastFilterType.Exclude
probe.IgnoreWater = true
probe.RespectCanCollide = true
local function refreshProbe(m)
local ig = { m }
for _, pl in ipairs(Players:GetPlayers()) do if pl.Character then table.insert(ig, pl.Character) end end
for _, n in ipairs({ "OceanClient", "OceanTest" }) do
local f = workspace:FindFirstChild(n); if f then table.insert(ig, f) end
end
local map = workspace:FindFirstChild("Map")
local z = map and map:FindFirstChild("Zones")
if z then table.insert(ig, z) end
probe.FilterDescendantsInstances = ig
end
local OFFS = { 0, 14, -14, 28, -28, 45, -45, 65, -65, 90, -90, 120, -120 }
local function clearDir(p, dir, len, half, yy, prev)
local best, bc
local y = yy or seaY(p)
for _, off in ipairs(OFFS) do
local d = rotY(dir, off)
local side = Vector3.new(-d.Z, 0, d.X)
local ok = true
for lane = -1, 1 do
for _, up in ipairs({ 1, 4 }) do
local from = Vector3.new(p.X, y + up, p.Z) + side * (lane * half)
if workspace:Raycast(from, d * len, probe) then ok = false; break end
end
if not ok then break end
end
if ok then
if not prev then return d end
local c = math.abs(off) + 0.5 * math.deg(math.acos(math.clamp(d:Dot(prev), -1, 1)))
if not bc or c < bc then best, bc = d, c end
end
end
return best
end
local function landHit(from, v)
local hit = workspace:Raycast(from, v, probe)
return hit and hit.Normal.Y < 0.6 and hit.Distance or nil
end
local function dryAhead(p, d)
local sea = seaY(p)
for _, k in ipairs({ 7, 14 }) do
local q = p + d * k
local hit = workspace:Raycast(q + Vector3.new(0, 5, 0), Vector3.new(0, -30, 0), probe)
if not hit or hit.Position.Y < sea + 0.5 then return false end
end
return true
end
local function clearLand(p, dir, len, prev)
local best, bc
for _, off in ipairs(OFFS) do
local d = rotY(dir, off)
local side = Vector3.new(-d.Z, 0, d.X)
local ok = true
for lane = -1, 1 do
for _, up in ipairs({ 0.6, 2.4 }) do
if landHit(p + Vector3.new(0, up, 0) + side * (lane * 3.2), d * len) then ok = false; break end
end
if not ok then break end
end
if ok and dryAhead(p, d) then
local c = math.abs(off) + (prev and 0.5 * math.deg(math.acos(math.clamp(d:Dot(prev), -1, 1))) or 0)
if not bc or c < bc then best, bc = d, c end
end
end
return best
end
VH.drive = function(m, goal, opt)
opt = opt or {}
local root, seat = m.PrimaryPart, VH.seatOf(m)
if not (root and seat) then return false, "model" end
VH.seat, VH.thr, VH.str = seat, 0, 0
local radius = opt.radius or 12
local dec = opt.boat and 13 or 26
local best, bestT = math.huge, os.clock() + 5
local stuck, side, nProbe, dirNow, nSay = 0, 1, 0, nil, 0
local nRev, revEnd = 0, 0
if not opt.boat then bestT = os.clock() + 3 end
while VH.on() do
local h = hum()
if not (h and h.Health > 0 and root.Parent) then VH.release(); return false, "gone" end
if h.SeatPart ~= seat then VH.release(); return false, "seat" end
if opt.guard and opt.guard() then VH.thr, VH.str = 0, 0; return false, "guard" end
if (tonumber(m:GetAttribute("Fuel")) or 1) <= 0 and opt.boat then VH.release(); return false, "fuel" end
local p = root.Position
local to = flat(goal - p)
local d = to.Magnitude
if d <= radius then break end
if opt.from and not opt.stop and d < 24 and to:Dot(flat(goal - opt.from)) < 0 then break end
local now = os.clock()
if d < best - 3 then best = d; if now > bestT then bestT = now end end
if opt.label and now > nSay then nSay = now + 1; setStatus(("%s เหลือ %d studs"):format(opt.label, math.floor(d / 10) * 10)) end
if now - bestT > (opt.boat and 3.5 or 4.5) then
stuck += 1
if m:GetAttribute("Sunk") ~= nil then VH.release(); return false, "gone" end
if stuck > (opt.tries or 6) then VH.thr, VH.str = 0, 0; return false, "stuck" end
side = -side
do
local lk = flat(root.CFrame.LookVector)
local cross = to:Dot(Vector3.new(-lk.Z, 0, lk.X))
side = (cross > 0 and -1 or 1) * (stuck % 3 == 0 and -1 or 1)
end
dbg("stuck", { n = stuck, boat = opt.boat == true, x = math.floor(p.X), z = math.floor(p.Z), gx = math.floor(goal.X), gz = math.floor(goal.Z), d = math.floor(d), clear = dirNow and true or false })
local t = os.clock()
while VH.on() and VH.seated(m) and os.clock() - t < (opt.boat and 4 or 2.2) do
VH.thr, VH.str = -1, side
task.wait()
end
best, bestT, dirNow = math.huge, os.clock(), nil
else
local look = flat(root.CFrame.LookVector)
look = look.Magnitude > 0.01 and look.Unit or Vector3.new(0, 0, -1)
local v = flat(root.AssemblyLinearVelocity):Dot(look)
local dir = to.Unit
local blocked = false
if opt.boat then
if now >= nProbe then
nProbe = now + 0.12
refreshProbe(m)
local len = math.min(math.clamp(math.abs(v) * 1.5, 45, 115), d + 6)
dirNow = clearDir(p, dir, len, opt.half or 4, nil, dirNow or nil)
if not dirNow then dirNow = false end
end
if dirNow then dir = dirNow elseif dirNow == false then blocked = true end
elseif now >= nProbe then
nProbe = now + 0.1
refreshProbe(m)
dirNow = clearLand(p, dir, math.min(math.clamp(math.abs(v) * 0.8, 14, 38), d + 4), dirNow or nil) or false
if v < 8 and now > nRev then
local sd = Vector3.new(-look.Z, 0, look.X)
for lane = -1, 1 do
for _, up in ipairs({ 0.6, 2.4 }) do
local hd = landHit(p + Vector3.new(0, up, 0) + sd * (lane * 2.6), look * 8.5)
if hd and hd < 7.5 and revEnd < now then
revEnd, nRev = now + 1.9, now + 2.8
side = dir:Dot(sd) > 0 and -1 or 1
end
end
end
end
end
if not opt.boat then
if dirNow then dir = dirNow elseif dirNow == false then blocked = true end
end
local right = Vector3.new(-look.Z, 0, look.X)
local ang = math.atan2(dir:Dot(right), dir:Dot(look))
local st = math.clamp(ang / (opt.boat and 0.55 or 0.5), -1, 1)
if math.abs(ang) < 0.035 then st = 0
elseif opt.boat and math.abs(st) < 0.18 then st = 0.18 * (st < 0 and -1 or 1) end
local want = opt.cap or 999
if opt.stop or opt.endSpeed then
local e = opt.endSpeed or 0
want = math.min(want, math.sqrt(e * e + 2 * dec * math.max(d - radius * 0.6, 0)) + 2)
end
local a = math.abs(ang)
if a > 1.1 then want = math.min(want, opt.boat and 26 or 11)
elseif a > 0.55 then want = math.min(want, opt.boat and 50 or 22) end
if blocked then want = opt.boat and math.min(want, 8) or 0 end
VH.str = st
VH.thr = v > want + 4 and -1 or (v > want and 0 or 1)
if now < revEnd then VH.thr, VH.str = -1, side; best = math.huge; bestT = now end
end
task.wait()
end
VH.str = 0
if opt.stop then VH.brake(m, 5) end
VH.thr = 0
return VH.on(), "ok"
end
VH.summon = function(kind, arg)
local f = ReplicatedStorage:FindFirstChild("VehicleRemotes")
local rf = f and f:FindFirstChild("CallVehicle")
if not rf then return nil end
local st = tostring(LP:GetAttribute(kind .. "CallState") or "")
if st:find("TOW_OFFER", 1, true) then
if not Cfg.SeaTow then setStatus("พาหนะอยู่ไกล: เปิด \"เรียกลุงเรือลาก\" หรือไปเอาเอง"); return nil end
arg = { tow = true }
end
local ok, res = pcall(function() return rf:InvokeServer(kind, arg) end)
dbg("summon", { kind = kind, state = st, ok = ok, res = type(res) == "table" and res.key or tostring(res) })
return ok and res or nil
end
VH.resetHome = function()
if not Cfg.SeaReset or isWanted() or heldFish() or LP:GetAttribute("Carrying") ~= nil then return false end
if VH.lastReset and os.clock() - VH.lastReset < 45 then return false end
VH.lastReset = os.clock()
local h, old = hum(), char()
if not h then return false end
setStatus("รีเซ็ตตัวกลับแพ...")
h.Health = 0
local t = os.clock()
while Alive and os.clock() - t < 15 do
if char() and char() ~= old and hrp() then break end
task.wait(0.2)
end
sleep(2.5)
return char() ~= old
end
local MARKETS = { Vector3.new(-20, 3, -27), Vector3.new(398, 3, -22) }
local function nearMarket(p)
local b, bd
for _, q in ipairs(MARKETS) do
local d = flat(q - p).Magnitude
if not bd or d < bd then b, bd = q, d end
end
return b, bd
end
VH.towState = function() return tostring(LP:GetAttribute("BoatCallState") or ""):find("_TOW_", 1, true) ~= nil end
VH.boardFail = function()
VH.mountN = (VH.mountN or 0) + 1
dbg("board fail", { n = VH.mountN, state = tostring(LP:GetAttribute("BoatCallState")), price = LP:GetAttribute("BoatTowPrice") })
if VH.towState() and Cfg.SeaTow then
local t, ask = os.clock(), -math.huge
while VH.on() and VH.towState() and os.clock() - t < 100 do
if tostring(LP:GetAttribute("BoatCallState")):find("TOW_OFFER", 1, true) and os.clock() - ask > 20 then
ask = os.clock()
VH.summon("Boat", { level = VH.bestLevel() })
end
setStatus("เรือจริงยังอยู่ไกล รอลุงเรือลากมาส่ง...")
sleep(1)
end
dbg("tow wait", { sec = math.floor(os.clock() - t), state = tostring(LP:GetAttribute("BoatCallState")) })
sleep(2)
return
end
if VH.mountN % 4 == 0 and not (VH.mountReset and os.clock() - VH.mountReset < 300) then
VH.mountReset = os.clock()
if VH.resetHome() then return end
end
setStatus("ขึ้นเรือไม่ได้ ลองใหม่")
sleep(math.min(2 * VH.mountN, 15))
end
VH.ensureBoat = function()
local r = hrp(); if not r then return nil end
local boat = VH.myBoat()
if boat and flat(boat.PrimaryPart.Position - r.Position).Magnitude < 60 and (VH.fuelShare(boat) > 0.01 or VH.pumpFor(boat)) then return boat end
local post = VH.postPos("Boat")
local dRaft = post and flat(post - r.Position).Magnitude or math.huge
local mk, dMk = nearMarket(r.Position)
if dRaft > 70 and dMk > 120 then
if not VH.resetHome() then
setStatus("ไปที่ท่าเรือเพื่อเรียกเรือ...")
if not arrive(mk + Vector3.new(0, 3, 0)) then return nil end
end
r = hrp(); if not r then return nil end
post = VH.postPos("Boat")
dRaft = post and flat(post - r.Position).Magnitude or math.huge
end
if dRaft <= 70 and dRaft > 9 and post then VH.approach(post, 9, 10) end
setStatus("เรียกเรือ...")
VH.summon("Boat", { level = VH.bestLevel() })
local t = os.clock()
while VH.on() and os.clock() - t < 9 do
boat, r = VH.myBoat(), hrp()
if boat and r and flat(boat.PrimaryPart.Position - r.Position).Magnitude < 140 then sleep(1); return VH.myBoat() end
task.wait(0.25)
end
setStatus("เรียกเรือไม่มา: " .. tostring(LP:GetAttribute("BoatCallState") or "?"))
return nil
end
VH.SPOTS = {
{ id = "Auto" }, { id = "OpenSea", lv = 1 }, { id = "RockIsland", lv = 1 }, { id = "DeepSea", lv = 2 }, { id = "FarDeep", lv = 3 }, { id = "KohTapu", lv = 1 },
}
VH.CORNER = Vector3.new(820, 0, -180)
VH.hasKoh = function()
local z = safeRequire(Config:FindFirstChild("Zones"))
return z and z.KohTapu ~= nil
end
VH.spotFor = function(boat)
local rank = VH.rank(boat:GetAttribute("BoatLevel") or LP:GetAttribute("BoatLevel"))
if VH.lvCap then rank = math.min(rank, VH.lvCap) end
local s = VH.SPOTS[Cfg.SeaSpot]
if s and s.lv and s.lv <= rank and (s.id ~= "KohTapu" or VH.hasKoh()) then return s.id end
return rank >= 3 and "FarDeep" or (rank == 2 and "DeepSea" or "RockIsland")
end
VH.target = function(id, p)
local x = math.clamp(p.X, -60, 480) + math.random(-70, 70)
if id == "DeepSea" or id == "FarDeep" then
local rad = id == "DeepSea" and 3200 or 3450
return Vector3.new(x, 0, 1700 - math.sqrt(rad * rad - (x - 220) ^ 2) - 50)
elseif id == "KohTapu" then
local c = Vector3.new(1490, 0, 1050)
local from = (p.X > 1100 and p.Z > 300) and flat(p) or VH.CORNER
local away = from - c
away = away.Magnitude > 1 and away.Unit or Vector3.new(-1, 0, 0)
return c + rotY(away, math.random(-25, 25)) * 115
elseif id == "RockIsland" then
local c = Vector3.new(230, 0, -760)
local map = workspace:FindFirstChild("Map")
local lb = map and map:FindFirstChild("LabelPoint_RockIsland", true)
if lb and lb:IsA("BasePart") then c = flat(lb.Position) end
local away = flat(p) - c
away = away.Magnitude > 1 and away.Unit or Vector3.new(0, 0, 1)
return c + away * 145
end
return Vector3.new(x, 0, -430)
end
local function halfOf(boat) return num(boat:GetAttribute("BoatLevel"), 1) >= 3 and 8 or 4.5 end
local function laneOut(p)
local pts = {}
if p.Z < -130 then return pts end
if p.X > 700 then return { VH.CORNER } end
local right = math.abs(p.X) >= math.abs(p.X - 418)
local wx = right and 418 or 0
local side = p.X < wx and -1 or 1
if p.Z > 20 then
local lane = right and (side < 0 and 215 or 630) or (side < 0 and -185 or 205)
table.insert(pts, Vector3.new(lane, 0, p.Z - 30))
table.insert(pts, Vector3.new(lane, 0, -130))
else
table.insert(pts, Vector3.new(wx + side * 105, 0, -150))
end
return pts
end
VH.sail = function(boat, goal, label)
local half = halfOf(boat)
local from = boat.PrimaryPart.Position
local east = goal.X > 800 and goal.Z > -130
local pts = (east and from.X > 800) and {} or laneOut(from)
if east and from.X <= 800 then table.insert(pts, VH.CORNER) end
for _, w in ipairs(pts) do
local ok, why = VH.drive(boat, w, { boat = true, half = half, radius = 36, label = label })
if not ok and why ~= "stuck" then return false, why end
end
return VH.drive(boat, goal, { boat = true, half = half, radius = 22, stop = true, label = label })
end
local function hold(boat)
return {
n = num(boat:GetAttribute("CrateFish"), 0), cap = num(boat:GetAttribute("CrateCap"), 8),
tied = num(boat:GetAttribute("CrateTiedCount"), 0), tiedMax = num(boat:GetAttribute("CrateTiedMax"), 1),
}
end
VH.isFull = function(boat)
if VH.forceSell then return true end
local s = hold(boat)
return s.n >= s.cap and (not hasBucket() or bucketFull() == true)
end
VH.hasCargo = function(boat)
local s = boat and hold(boat) or { n = 0, tied = 0 }
return s.n > 0 or s.tied > 0 or num(LP:GetAttribute("BucketCount"), 0) > 0
end
local function waitNoHeld(sec)
local t = os.clock()
while Alive and heldFish() and os.clock() - t < sec do task.wait(0.08) end
return heldFish() == nil
end
VH.storeHeld = function()
local hf = heldFish()
if not hf then return true end
local boat = VH.myBoat()
local small = hf:GetAttribute("BucketOk") == true
local s = boat and hold(boat)
if s and (s.n < s.cap or (not small and s.tied < s.tiedMax)) then
setStatus("เก็บปลาเข้าลังเรือ...")
local r = call("BoatCrate", "Put")
if okRes(r) and waitNoHeld(2.5) then return true end
if not okRes(r) then dbg("crate put", r) end
end
if heldFish() and small and hasBucket() and not bucketFull() then
setStatus("ใส่ปลาลงถัง...")
call(RE.FishBucket, "Put")
if waitNoHeld(2.5) then return true end
end
if heldFish() then
local id = heldId()
setStatus("ไม่มีที่เก็บปลาตัวนี้ ปล่อยคืน...")
if id then call(RE.ReleaseHeldFish, "Release", id) end
if small then VH.forceSell = true end
if not waitNoHeld(3) then sleep(1) end
end
return heldFish() == nil
end
local AIMS = { 90, -90, 60, -60, 120, -120, 0, 180 }
VH.aim = function()
local boat, r = VH.myBoat(), hrp()
local look = boat and flat(boat.PrimaryPart.CFrame.LookVector) or Vector3.new(0, 0, -1)
look = look.Magnitude > 0.01 and look.Unit or Vector3.new(0, 0, -1)
local d = rotY(look, AIMS[(VH.aimI - 1) % #AIMS + 1])
if r then pcall(function() r.CFrame = CFrame.lookAt(r.Position, r.Position + d) end) end
return d
end
VH.castFail = function(k)
VH.failN += 1
VH.aimI += 1
if k == "BUCKET_FULL" then
VH.forceSell = true
elseif k:sub(1, 14) == "CAST_NEED_BOAT" or k == "CAST_NEED_OWN_BOAT3" then
VH.lvCap = (k == "CAST_NEED_BOAT2") and 1 or 2
VH.spot = nil
elseif VH.failN >= 8 then
VH.failN, VH.spot = 0, nil
end
setStatus("เหวี่ยงไม่สำเร็จ: " .. k)
sleep(0.8)
end
VH.dock = function(boat)
local rank = num(boat:GetAttribute("BoatLevel"), 1)
local p = boat.PrimaryPart.Position
local base = math.abs(p.X) < math.abs(p.X - 418) and 0 or 418
if (VH.sellFail or 0) >= 1 then base = 418 - base end
if (VH.fuelFail or 0) % 2 == 1 then base = 418 - base end
local pump = rank >= 3 or (Cfg.SeaRefuel and VH.fuelShare(boat) < 0.6) or VH.fuelTest
local side = pump and 1 or -1
local px = base + side * 40.65
local pz = (pump and -25 or -45) + (base == 418 and 5 or 0)
local half = halfOf(boat)
local function go(x, z, o)
o.boat, o.half, o.label = true, half, "กลับท่าเรือ"
local ok, why = VH.drive(boat, Vector3.new(x, 0, z), o)
return ok, why
end
if p.X > 700 and p.Z > -130 then
local okC, whyC = go(VH.CORNER.X, VH.CORNER.Z, { radius = 50, endSpeed = 60 })
if not okC and whyC ~= "stuck" then return false, whyC end
end
local ok, why = go(px + side * 45, -210, { radius = 35, endSpeed = 34 })
if not ok and why ~= "stuck" then return false, why end
ok, why = go(px + side * (half + 9), pz - 48, { radius = 9, endSpeed = 13 })
if not ok and why ~= "stuck" then return false, why end
go(px + side * (half + 3), pz - 2, { radius = 6, stop = true, cap = 13, tries = 2 })
local t = os.clock()
while VH.on() and os.clock() - t < 3 do
if boat:GetAttribute("DockAt") ~= nil or boat:GetAttribute("MoorBerth") ~= nil then sleep(1); break end
task.wait(0.1)
end
local _, d = nearMarket(boat.PrimaryPart.Position)
return VH.on() and d < 140, "ok"
end
local function marketAt()
local part = findShopPart("fish_market")
if part then return part.Position end
local r = hrp()
local q = r and nearMarket(r.Position)
return q
end
local function sellSpot()
local r = hrp(); if not r then return nil end
local map = workspace:FindFirstChild("Map")
local best, bd
for _, n in ipairs({ "Village", "Pier2Head" }) do
local f = map and map:FindFirstChild(n)
f = f and f:FindFirstChild("FishMarket")
local a = f and f:FindFirstChild("Anchor")
local p = (a and a:IsA("BasePart")) and a.Position or (n == "Village" and Vector3.new(-24, 3, -30) or Vector3.new(394, 3, -25))
local q = p + Vector3.new(10, 2.5, 0)
local d = flat(q - r.Position).Magnitude
if not bd or d < bd then best, bd = q, d end
end
return best
end
local function pierLanding(p)
local base = math.abs(p.X) < math.abs(p.X - 418) and 0 or 418
local zc = base == 0 and -25 or -20
if math.abs(p.X - base) > 58 or p.Z < zc - 40 or p.Z > zc + 34 then return nil end
local side = p.X < base and -1 or 1
return Vector3.new(base + side * 34.5, 3, math.clamp(p.Z, zc - 21, zc + 21)), side
end
local function jumpTo(land)
local h, r = hum(), hrp()
if not (h and r) then return false end
local p = r.Position
local feet = p.Y - h.HipHeight - r.Size.Y / 2
local g = workspace.Gravity
local rise = math.max(land.Y - feet, 0) + 3.4
local vy = math.sqrt(2 * g * rise)
local air = (vy + math.sqrt(math.max(vy * vy - 2 * g * (land.Y - feet), 0))) / g
local d = flat(land - p)
local vx = math.min(d.Magnitude / math.max(air, 0.25), 36)
local c0 = char()
local before = {
attach = c0 and c0:GetAttribute("DeckAttachLocal"), anchored = r.Anchored, ws = h.WalkSpeed, jp = h.JumpPower, jh = h.JumpHeight,
state = tostring(h:GetState()):gsub("Enum.HumanoidStateType.", ""), plat = h.PlatformStand, lock = moveLockReason(),
}
h:MoveTo(land)
h.Jump = true
local t0 = os.clock()
while Alive and os.clock() - t0 < 0.6 do
local cc = char()
if not (cc and cc:GetAttribute("DeckAttachLocal")) and h:GetState() ~= Enum.HumanoidStateType.Landed and os.clock() - t0 > 0.1 then break end
h:MoveTo(land); h.Jump = true
task.wait()
end
if r.Anchored then r.Anchored = false end
h:ChangeState(Enum.HumanoidStateType.Jumping)
local t = os.clock()
VH.lastHopInfo = before
r.AssemblyLinearVelocity = (d.Magnitude > 0.1 and d.Unit or Vector3.zero) * vx + Vector3.new(0, vy, 0)
while Alive and os.clock() - t < air + 0.25 do
r = hrp(); if not r then return false end
local to = flat(land - r.Position)
if to.Magnitude < 1 then break end
h:MoveTo(land)
r.AssemblyLinearVelocity = to.Unit * vx + Vector3.new(0, r.AssemblyLinearVelocity.Y, 0)
task.wait()
end
r = hrp()
if r then r.AssemblyLinearVelocity = Vector3.new(0, math.min(r.AssemblyLinearVelocity.Y, 0), 0) end
h:MoveTo(land)
sleep(0.25)
return true
end
VH.hopAshore = function(goal)
do
local boat, r = VH.myBoat(), hrp()
local land = boat and r and VH.aboard(boat) and pierLanding(boat.PrimaryPart.Position)
if land then
for k = 1, 2 do
jumpTo(land + Vector3.new(k == 1 and 0 or (land.X < (boat.PrimaryPart.Position.X) and -3 or 3), 0, 0))
local rr = hrp()
local ok = rr and not VH.aboard(VH.myBoat()) and rr.Position.Y > 2.5
dbg("hop pier", { try = k, ok = ok, x = rr and math.floor(rr.Position.X), z = rr and math.floor(rr.Position.Z), y = rr and math.floor(rr.Position.Y), info = VH.lastHopInfo })
if ok then return true end
end
end
end
for _ = 1, 3 do
local boat = VH.myBoat()
local h, r = hum(), hrp()
if not (h and r and VH.on()) then return false end
if h.SeatPart or not boat or not VH.aboard(boat) then return true end
seeParams.FilterDescendantsInstances = { char(), workspace:FindFirstChild("Vehicles") }
local p = r.Position
local sea = seaY(p)
local feet = p.Y - h.HipHeight - r.Size.Y / 2
local function deckAt(x, z)
local hit = workspace:Raycast(Vector3.new(x, p.Y + 5, z), Vector3.new(0, -14, 0), seeParams)
local y = hit and hit.Position.Y
if y and y > sea + 1 and y < feet + 5 and hit.Normal.Y > 0.8 then return y end
return nil
end
local best, bs
for i = 0, 23 do
local a = i * math.pi / 12
local dx, dz = math.cos(a), math.sin(a)
for rad = 4, 16, 1 do
local x, z = p.X + dx * rad, p.Z + dz * rad
local y = deckAt(x, z)
if y then
local y2 = deckAt(x + dx * 1.5, z + dz * 1.5)
if y2 and math.abs(y2 - y) < 0.5 then
local land = Vector3.new(x + dx * 1.2, y, z + dz * 1.2)
local from = Vector3.new(p.X, y + 2.6, p.Z)
if not workspace:Raycast(from, Vector3.new(land.X - p.X, 0, land.Z - p.Z), seeParams) then
local sc = rad + flatDist(land, goal) * 0.35
if not bs or sc < bs then best, bs = land, sc end
end
end
break
end
end
end
if not best then return false end
local d = flat(best - p)
local g = workspace.Gravity
local vy = math.clamp(math.sqrt(2 * g * math.max(best.Y - feet + 2.5, 2)), 28, 50)
local air = (vy + math.sqrt(math.max(vy * vy - 2 * g * (best.Y - feet), 0))) / g
local vx = math.min(d.Magnitude / math.max(air, 0.2), 34)
local dir = d.Magnitude > 0.1 and d.Unit or Vector3.zero
h:MoveTo(best)
h:ChangeState(Enum.HumanoidStateType.Jumping)
local t = os.clock()
r.AssemblyLinearVelocity = dir * vx + Vector3.new(0, vy, 0)
while Alive and os.clock() - t < air + 0.15 do
r = hrp(); if not r then return false end
if flatDist(r.Position, best) < 1.2 then break end
local v = r.AssemblyLinearVelocity
r.AssemblyLinearVelocity = flat(best - r.Position).Unit * vx + Vector3.new(0, v.Y, 0)
task.wait()
end
r = hrp()
if r then r.AssemblyLinearVelocity = Vector3.new(0, math.min(r.AssemblyLinearVelocity.Y, 0), 0); h:MoveTo(r.Position) end
sleep(0.2)
dbg("hop", { dist = math.floor(d.Magnitude * 10) / 10, rise = math.floor((best.Y - feet) * 10) / 10, ok = not VH.aboard(VH.myBoat()) })
if not VH.aboard(VH.myBoat()) then return true end
end
return false
end
local function toMarket()
local at = marketAt(); if not at then return false end
local r = hrp(); if not r then return false end
if (at - r.Position).Magnitude <= 11 then return true end
setStatus("ขึ้นท่าไปหาแม่ค้า...")
local spot = sellSpot() or at
local t0 = os.clock()
while Alive and moveLockReason() and os.clock() - t0 < 3 do task.wait(0.05) end
local ok = VH.go(spot)
local rr = hrp()
if not ok then
dbg("market far", { me = rr and { math.floor(rr.Position.X), math.floor(rr.Position.Y), math.floor(rr.Position.Z) }, spot = { math.floor(spot.X), math.floor(spot.Z) },
npc = { math.floor(at.X), math.floor(at.Z) }, prompt = findShopPart("fish_market") ~= nil, lock = moveLockReason() })
end
local m2 = marketAt()
return rr ~= nil and m2 ~= nil and flat(m2 - rr.Position).Magnitude <= 13
end
local function backToBoat(boat)
if VH.approach(function() return boat.Parent and boat.PrimaryPart and VH.seatOf(boat).Position or nil end, 10, 10) then return true end
local seat = boat.Parent and VH.seatOf(boat)
return seat ~= nil and VH.go(seat.Position + Vector3.new(0, 3, 0))
end
local function sellCrateHere()
local a
for _ = 1, 6 do
a = call("CounterSale", "Start", "boat")
if okRes(a) or keyOf(a) ~= "COUNTER_BUSY" or not VH.on() then break end
setStatus("แม่ค้าชั่งปลาให้คนอื่นอยู่ รอคิว...")
sleep(1.5)
end
if not okRes(a) and keyOf(a) ~= "COUNTER_ALREADY" then dbg("sale start", a); return false end
sleep(0.9)
local b = call("CounterSale", "Confirm")
if okRes(b) then return true end
dbg("sale confirm", b)
call("CounterSale", "Cancel")
return false
end
local function crateList(boat)
local l = {}
for _, c in ipairs(boat:GetChildren()) do
if c:IsA("Model") and (c.Name == "BoatCrate" or c.Name:match("^BoatCrate%d+$")) then
table.insert(l, { i = num(c:GetAttribute("CrateIndex"), num(c.Name:match("%d+$"), 1)), m = c })
end
end
table.sort(l, function(a, b) return a.i < b.i end)
return l
end
VH.sellAll = function(boat)
local before = money()
local sold = false
local function heap(c)
for _, q in ipairs(c:GetDescendants()) do
if q:IsA("BasePart") and q.Name:find("Heap") and q.Transparency < 0.5 then return true end
end
return false
end
local fails, nFail = {}, 0
for _ = 1, 16 do
if not VH.on() or not boat.Parent or hold(boat).n <= 0 or nFail >= 6 then break end
local tw = os.clock()
while VH.on() and boat:GetAttribute("CrateLifted") ~= nil and LP:GetAttribute("Carrying") ~= "FishCrate" and os.clock() - tw < 6 do task.wait(0.1) end
local c
for _, x in ipairs(crateList(boat)) do
local sc = (fails[x.i] or 0) * 10 + (heap(x.m) and 0 or 5) + x.i * 0.1
if not c or sc < c.sc then x.sc = sc; c = x end
end
if not c then
nFail += 1
sleep(0.5)
else
local n0 = hold(boat).n
setStatus(("ยกลังปลา %d/%d ไปขาย..."):format(n0, hold(boat).cap))
local function crateAt()
if not c.m.Parent then
for _, x in ipairs(crateList(boat)) do if x.i == c.i then c.m = x.m end end
if not c.m.Parent then return nil end
end
for _, q in ipairs(c.m:GetDescendants()) do
if q:IsA("BasePart") and not q.Name:find("Heap") then return q.Position end
end
return c.m:GetPivot().Position
end
local r = call("BoatCrate", "Lift", c.i)
if not okRes(r) then
if not VH.approach(crateAt, 4.5, 8) then
local q = crateAt()
if q then VH.go(q + Vector3.new(0, 3, 0)) end
end
r = call("BoatCrate", "Lift", c.i)
end
if okRes(r) then
local t = os.clock()
while Alive and LP:GetAttribute("Carrying") ~= "FishCrate" and os.clock() - t < 2 do task.wait(0.05) end
local at, me = marketAt(), hrp()
local done = false
if at and me and (at - me.Position).Magnitude <= 13 then done = sellCrateHere() end
if not done and toMarket() then
done = sellCrateHere()
if not done then sleep(1); done = sellCrateHere() end
end
sold = sold or done
if done then
t = os.clock()
while VH.on() and hold(boat).n >= n0 and os.clock() - t < 2.5 do task.wait(0.05) end
else
fails[c.i] = (fails[c.i] or 0) + 1
nFail += 1
end
sleep(0.4)
if LP:GetAttribute("Carrying") == "FishCrate" then
backToBoat(boat)
call("PutDown")
sleep(0.5)
end
if num(LP:GetAttribute("BucketCount"), 0) > 0 and toMarket() then
call(RE.FishBucket, "Quote"); sleep(0.3)
if okRes(call(RE.FishBucket, "Sell")) then sold = true end
sleep(0.3)
end
else
local key, me = keyOf(r), hrp()
fails[c.i] = (fails[c.i] or 0) + 1
if key == "BOAT_CRATE_EMPTY" then fails[c.i] += 50 else nFail += 1 end
dbg("crate lift", { key = key, idx = c.i, n = n0, seat = hum() and hum().SeatPart ~= nil, y = me and math.floor(me.Position.Y) })
sleep(0.5)
end
local q = hold(boat)
if q.n > 0 or q.tied > 0 then backToBoat(boat) end
end
end
local tf = 0
for _ = 1, 16 do
if not VH.on() or hold(boat).tied <= 0 or tf >= 5 then break end
local f = boat:FindFirstChild("TiedFish")
local fish
for _, v in ipairs(f and f:GetChildren() or {}) do
if v:GetAttribute("FishId") and v:GetAttribute("OwnerId") == UID then fish = v; break end
end
if not fish then
tf += 1
sleep(0.6)
else
setStatus("ขายปลาตัวใหญ่...")
VH.approach(function() return posOf(fish) end, tf == 0 and 10 or 7, 10)
local r = call("BoatCrate", "Untie", tostring(fish:GetAttribute("FishId")))
if not okRes(r) then
dbg("untie", r)
tf += 1
sleep(0.6)
backToBoat(boat)
else
sleep(0.5)
if heldFish() and toMarket() then
local id = heldId()
local q = id and call(RE.SellFish, id)
if not okRes(q) and id then sleep(1); q = call(RE.SellFish, id) end
if okRes(q) then sold = true else dbg("sell big", q); tf += 1 end
end
waitNoHeld(1.5)
if heldFish() then break end
if hold(boat).tied > 0 then backToBoat(boat) end
end
end
end
if VH.on() and num(LP:GetAttribute("BucketCount"), 0) > 0 and toMarket() then
call(RE.FishBucket, "Quote"); sleep(0.3)
local r = call(RE.FishBucket, "Sell")
if okRes(r) then sold = true else dbg("bucket sell", r) end
end
local rest = hold(boat)
if VH.on() and (rest.n > 0 or rest.tied > 0) then
dbg("left over", { n = rest.n, cap = rest.cap, tied = rest.tied, lv = boat:GetAttribute("BoatLevel"), fails = nFail, tf = tf, lifted = boat:GetAttribute("CrateLifted") ~= nil })
end
if sold then
Stats.sold += 1
Stats.trips = (Stats.trips or 0) + 1
sleep(0.5)
setStatus(("ขายแล้ว +฿%d"):format(math.max(0, money() - before)))
VH.forceSell = false
end
if VH.on() and Cfg.AutoBuyRod and RodLib.nextBuy() and toMarket() then pcall(RodLib.buyHere) end
return sold
end
local function firePrompt(pr, done)
local ways = {
function() if fireproximityprompt then fireproximityprompt(pr) end end,
function() pr:InputHoldBegin(); task.wait((pr.HoldDuration or 0) + 0.15); pr:InputHoldEnd() end,
function() if fireproximityprompt then fireproximityprompt(pr, 1, true) end end,
}
if VH.pressWay then table.insert(ways, 1, ways[VH.pressWay]) end
for i, way in ipairs(ways) do
if not (pr and pr.Parent) then return false end
local t = os.clock()
while not pr.Enabled and os.clock() - t < 1.5 do task.wait(0.05) end
pcall(way)
t = os.clock()
while os.clock() - t < 1.5 do
if done() then
if not VH.pressWay then VH.pressWay = i end
dbg("press", { prompt = pr.Name, slot = i, way = VH.pressWay })
return true
end
task.wait(0.05)
end
end
return false
end
local PUMP_AT = { Vector3.new(29, 5.5, -29), Vector3.new(447, 5.5, -24) }
local function pumpsNear(p, range)
local l = {}
for _, m in ipairs(CollectionService:GetTagged("FuelPump")) do
local pr = m:IsDescendantOf(workspace) and m:FindFirstChild("HosePrompt", true)
local q = pr and (posOf(pr.Parent) or posOf(m))
if q and flat(q - p).Magnitude <= range then table.insert(l, { pr = pr, at = q, d = flat(q - p).Magnitude }) end
end
table.sort(l, function(x, y) return x.d < y.d end)
return l
end
local function nearestPump()
local r = hrp(); if not r then return nil end
local q = pumpsNear(r.Position, 2000)[1]
return q, q and q.d
end
VH.pumpFor = function(m)
local p = m.PrimaryPart and m.PrimaryPart.Position
if not p then return nil end
for _, q in ipairs(PUMP_AT) do if flat(q - p).Magnitude < 52 then return q end end
return nil
end
local function holdingHose()
for _, h in ipairs(CollectionService:GetTagged("FuelHoseOwn")) do
if (h:GetAttribute("HeldBy") or 0) == UID then return true end
end
return false
end
local function walkNear(at, range, secs)
local r = hrp(); if not r then return false end
local t = os.clock()
while Alive and moveLockReason() and os.clock() - t < 3 do task.wait(0.05) end
if (at - r.Position).Magnitude <= range then return true end
if VH.aboard(VH.myBoat()) or (at - r.Position).Magnitude > 25 then
VH.go(at)
r = hrp()
if r and (at - r.Position).Magnitude <= range then return true end
end
return VH.approach(at, range, secs or 12)
end
VH.refuel = function(m)
local f0 = VH.fuelShare(m)
local root = m.PrimaryPart
if not root then return false end
local function fail(why, extra)
local r = hrp()
dbg("refuel", { why = why, fuel = math.floor(VH.fuelShare(m) * 100), me = r and { math.floor(r.Position.X), math.floor(r.Position.Y), math.floor(r.Position.Z) },
veh = { math.floor(root.Position.X), math.floor(root.Position.Z) }, fpp = fireproximityprompt ~= nil, way = VH.pressWay, hose = holdingHose(), info = extra,
refueling = LP:GetAttribute("FuelRefueling"), carrying = LP:GetAttribute("Carrying") })
return false
end
if money() < 50 then setStatus("เงินไม่พอเติมน้ำมัน (เหลือ ฿" .. math.floor(money()) .. ")"); sleep(2); return fail("เงินไม่พอ") end
setStatus("เติมน้ำมัน...")
local list = pumpsNear(root.Position, 62)
if #list == 0 then
local q = VH.pumpFor(m)
if not q then return fail("ปั๊มไกลเกินสาย") end
walkNear(q, 8, 14)
local t = os.clock()
repeat list = pumpsNear(root.Position, 62); if #list > 0 then break end; task.wait(0.25) until os.clock() - t > 8
if #list == 0 then return fail("ยังไม่โหลดปั๊ม") end
end
unequipAll()
local used
for _ = 1, 2 do
for _, q in ipairs(list) do
if not VH.on() then return false end
if holdingHose() then used = used or q; break end
if walkNear(q.at, 6.5, 12) and firePrompt(q.pr, holdingHose) then used = q; break end
end
if used then break end
end
if not used then return fail("หยิบหัวจ่ายไม่ได้", { pumps = #list, enabled = list[1].pr.Enabled, dist = hrp() and math.floor((list[1].at - hrp().Position).Magnitude) }) end
local nozzle
for _, q in ipairs(m:GetDescendants()) do
if q:IsA("ProximityPrompt") and q:GetAttribute("FuelPrompt") == "Refuel" then nozzle = q; break end
end
local function filling() return LP:GetAttribute("FuelRefueling") == true or VH.fuelShare(m) > f0 + 0.01 end
local started = false
if nozzle then
local function capAt() return nozzle.Parent and posOf(nozzle.Parent) or nil end
local reach = math.clamp((nozzle.MaxActivationDistance or 7) - 1, 4, 7)
local function edgeSpot()
local q = capAt()
if not q or not m.Name:find("^Boat_") then return nil end
local base = math.abs(q.X) < math.abs(q.X - 418) and 0 or 418
local zc = base == 0 and -25 or -20
if math.abs(q.X - base) > 62 or q.Z < zc - 40 or q.Z > zc + 34 then return nil end
return Vector3.new(base + (q.X < base and -1 or 1) * 39.2, 6, math.clamp(q.Z, zc - 23, zc + 23))
end
local deckRay = RaycastParams.new()
deckRay.FilterType = Enum.RaycastFilterType.Include
deckRay.FilterDescendantsInstances = { m }
deckRay.RespectCanCollide = true
local function deckSpot()
local q = capAt()
if not q or not m.Name:find("^Boat_") then return nil end
local sea, best, bd = seaY(q), nil, nil
for _, rad in ipairs({ 1.5, 2.5, 3.5, 4.5, 5.5 }) do
for k = 0, 11 do
local a = k * math.pi / 6
local hit = workspace:Raycast(Vector3.new(q.X + math.cos(a) * rad, q.Y + 5, q.Z + math.sin(a) * rad), Vector3.new(0, -11, 0), deckRay)
if hit and hit.Normal.Y > 0.85 and hit.Position.Y > sea + 0.6 and hit.Position.Y < q.Y + 2 then
local p = hit.Position + Vector3.new(0, 3.1, 0)
local d = (p - q).Magnitude
if d < 6.6 and (not bd or d < bd) then best, bd = p, d end
end
end
end
return best
end
local useDeck = false
VH.edgeSpot = function()
local q, e1 = capAt(), edgeSpot()
local near = q and e1 and (q - e1).Magnitude <= 7.4
local d1 = (useDeck or not near) and deckSpot() or nil
return d1 or e1 or deckSpot()
end
local e = VH.edgeSpot()
if e and (hrp() and (e - hrp().Position).Magnitude > 4) and VH.aboard(m) then VH.go(e) end
if e and VH.approach(e, 1.6, 8) then
local q, rr = capAt(), hrp()
local far = q and rr and (q - rr.Position).Magnitude or 99
if far <= (nozzle.MaxActivationDistance or 7) + 1 and firePrompt(nozzle, filling) then started = true end
dbg("edge", { far = math.floor(far * 10) / 10, ok = started })
end
for k = 1, 2 do
if started then break end
if not VH.on() then break end
if not VH.approach(capAt, reach, 12) then
local c = capAt()
if c then VH.go(c + Vector3.new(0, 1, 0)) end
end
if firePrompt(nozzle, filling) then started = true; break end
end
end
if started then
local t, last, lastT, wet = os.clock(), VH.fuelShare(m), os.clock(), 0
local again, nWet = 0, 0
while VH.on() and os.clock() - t < 150 and VH.fuelShare(m) < 0.985 do
local f = VH.fuelShare(m)
if f > last + 0.002 then last, lastT = f, os.clock() end
if os.clock() - lastT > 2 and again < 4 and LP:GetAttribute("FuelRefueling") ~= true and holdingHose() and nozzle.Parent and money() >= 50 then
again += 1
local e = VH.edgeSpot()
if e and hrp() and (e - hrp().Position).Magnitude > 2.5 then VH.go(e) end
local okAgain = firePrompt(nozzle, function() return LP:GetAttribute("FuelRefueling") == true end)
dbg("refill", { try = again, ok = okAgain, fuel = math.floor(f * 100) })
lastT = os.clock()
end
if os.clock() - lastT > 6 then break end
local hh, rr = hum(), hrp()
if hh and rr and VH.edgeSpot and not hh.SeatPart and (isSwimming(hh) or (rr.Position.Y < 4 and hh.FloorMaterial == Enum.Material.Air)) then
wet = (wet or 0) + 0.25
if wet >= 0.75 then
wet = 0
nWet += 1
if nWet >= 2 then useDeck = not useDeck end
local e = VH.edgeSpot()
if e then dbg("wet", { y = math.floor(rr.Position.Y * 10) / 10 }); VH.go(e); hh:MoveTo(e) end
end
else wet = 0 end
setStatus(("เติมน้ำมัน %d%%"):format(math.floor(f * 100)))
task.wait(0.25)
end
else
local r, c = hrp(), nozzle and posOf(nozzle.Parent)
fail("จ่อถังไม่ติด", { found = nozzle ~= nil, enabled = nozzle and nozzle.Enabled, dist = r and c and math.floor((c - r.Position).Magnitude), max = nozzle and nozzle.MaxActivationDistance })
end
if LP:GetAttribute("FuelRefueling") == true and nozzle then firePrompt(nozzle, function() return LP:GetAttribute("FuelRefueling") ~= true end) end
if holdingHose() and walkNear(used.at, 6.5, 12) then firePrompt(used.pr, function() return not holdingHose() end) end
local ok = VH.fuelShare(m) > f0 + 0.03
if ok then
dbg("refuel ok", { from = math.floor(f0 * 100), to = math.floor(VH.fuelShare(m) * 100), way = VH.pressWay })
setStatus(("เติมน้ำมันแล้ว %d%%"):format(math.floor(VH.fuelShare(m) * 100)))
end
return ok
end
VH.dry = function(boat)
if not Cfg.SeaRefuel and not VH.warnFuel then
VH.warnFuel = true
dbg("dry", "SeaRefuel off")
setStatus("น้ำมันหมด! สวิตช์ \"เติมน้ำมันอัตโนมัติ\" ปิดอยู่ · เปิดในแท็บตกปลา")
sleep(3)
end
if Cfg.SeaRefuel and VH.pumpFor(boat) and (VH.dryFail or 0) < 3 then
setStatus("น้ำมันหมดข้างท่า เติมจากปั๊มเลย...")
if VH.seated(boat) and not VH.dismount(boat) then return end
if VH.hasCargo(boat) and money() < 4000 then pcall(VH.sellAll, boat) end
if VH.refuel(boat) then VH.dryFail = 0; VH.spot = nil; return end
VH.dryFail = (VH.dryFail or 0) + 1
setStatus(("เติมน้ำมันไม่สำเร็จ ลองใหม่ (%d/3)"):format(VH.dryFail))
sleep(2)
return
end
if LP:GetAttribute("TowState") ~= nil then
setStatus("ลุงเรือลากกำลังมา / กำลังลากกลับ..."); VH.towAt = os.clock(); sleep(1.5)
VH.dryFail = 0
return
end
if Cfg.SeaTow and not (VH.towAsk and os.clock() - VH.towAsk < 25) then
VH.towAsk = os.clock()
setStatus("น้ำมันหมด เรียกลุงเรือลาก...")
if not VH.seated(boat) then VH.mount(boat) end
local f = RemotesF:FindFirstChild("MarineInspect") or ReplicatedStorage:FindFirstChild("MarineInspect")
if f then pcall(function() f:FireServer("tow") end) end
local t = os.clock()
while VH.on() and LP:GetAttribute("TowState") == nil and os.clock() - t < 8 do task.wait(0.2) end
dbg("tow", { found = f ~= nil, state = tostring(LP:GetAttribute("TowState")), money = money() })
if LP:GetAttribute("TowState") ~= nil then VH.dryFail = 0; return end
end
setStatus("น้ำมันหมด กลับแพแล้วเรียกเรือใหม่...")
if VH.seated(boat) then VH.dismount(boat) end
if not VH.resetHome() then sleep(5) end
VH.dryFail = 0
end
VH.nextBoat = function()
local lv = VH.bestLevel() + 1
if lv > 3 then return nil end
local e = RodLib.Econ
local t = type(e) == "table" and type(e.Shop) == "table" and e.Shop.Boats
return lv, type(t) == "table" and tonumber(t[lv]) or nil
end
VH.buyBoat = function(boat)
local lv, price = VH.nextBoat()
if not (lv and price) or money() < price + num(Cfg.BoatKeepMoney, 0) then return false end
if VH.buyTry and os.clock() - VH.buyTry < 300 then return false end
VH.buyTry = os.clock()
if not VH.mount(boat) then return false end
local half = halfOf(boat)
for _, w in ipairs({ Vector3.new(-120, 0, -150), Vector3.new(-300, 0, 60), Vector3.new(-305, 0, 285) }) do
VH.drive(boat, w, { boat = true, half = half, radius = 14, stop = true, label = "ไปอู่เรือ" })
end
setStatus(("ซื้อเรือ Lv%d (฿%d)..."):format(lv, price))
local e = call("BoatGarage", "Enter")
dbg("garage enter", e)
sleep(2.5)
local r = call(RE.ShopBuy, "boat_shop", "boat_" .. lv)
dbg("buyBoat", r)
sleep(1)
call("BoatGarage", "Leave")
sleep(2.5)
setStatus(okRes(r) and ("ซื้อเรือ Lv" .. lv .. " แล้ว") or ("ซื้อเรือไม่ได้: " .. keyOf(r)))
VH.lvCap, VH.spot = nil, nil
return okRes(r)
end
VH.goSell = function(boat)
if not VH.mount(boat) then return false end
setStatus(VH.hasCargo(boat) and "ปลาเต็มเรือ กลับไปขาย..." or "น้ำมันใกล้หมด กลับไปเติม...")
local ok, why = VH.dock(boat)
if not ok then
setStatus("จอดท่าไม่สำเร็จ (" .. tostring(why) .. ") ลองใหม่")
sleep(1)
return false
end
if not VH.dismount(boat) then return false end
local cargo = VH.hasCargo(boat)
local sold = cargo and VH.sellAll(boat)
if cargo and not sold then VH.sellFail = (VH.sellFail or 0) + 1 else VH.sellFail = 0 end
if VH.sellFail >= 3 then
setStatus("ขายไม่สำเร็จ 3 รอบ หยุดพัก 20 วิ (ส่งไฟล์ shawtyX_log.txt ให้ผู้พัฒนาได้)")
sleep(20)
VH.sellFail = 0
end
if VH.on() and Cfg.SeaRefuel and (VH.fuelShare(boat) < 0.6 or VH.fuelTest) then
VH.fuelTest = nil
local okP, res = pcall(VH.refuel, boat)
if not okP then dbg("refuel error", tostring(res)) end
if okP and res then VH.fuelFail = 0
elseif VH.fuelShare(boat) < 0.3 then
setStatus("เติมน้ำมันไม่สำเร็จ ลองอีกครั้ง...")
sleep(1.5)
okP, res = pcall(VH.refuel, boat)
VH.fuelFail = (okP and res) and 0 or (VH.fuelFail or 0) + 1
end
end
if VH.on() and Cfg.AutoBuyBoat and sold then pcall(VH.buyBoat, boat) end
VH.spot = nil
return sold
end
VH.seaOnce = function()
Cfg._onBoat = true
if not VH.told then
VH.told = true
local b = VH.myBoat()
dbg("sea start", { exec = identifyexecutor and tostring((identifyexecutor())) or "?", touch = UserInputService.TouchEnabled, move = Cfg.MoveMode, refuel = Cfg.SeaRefuel,
tow = Cfg.SeaTow, reset = Cfg.SeaReset, spot = Cfg.SeaSpot, min = Cfg.FishMinPrice, lv = LP:GetAttribute("BoatLevel"), owned = tostring(LP:GetAttribute("BoatsOwned")),
fuel = b and math.floor(VH.fuelShare(b) * 100), bucket = hasBucket() and true or false, fpp = fireproximityprompt ~= nil, money = math.floor(money()), party = LP:GetAttribute("PartyBoatHost") })
end
if LP:GetAttribute("Jailed") == true or LP:GetAttribute("InJail") == true then setStatus("ติดคุกอยู่ รอ..."); sleep(3); return end
if onShift() then setStatus("อยู่ในกะกรีดยาง ออกกะก่อนค่อยออกเรือ"); sleep(3); return end
local h = hum()
if not (h and h.Health > 0 and hrp()) then sleep(0.5); return end
local boat = VH.myBoat()
if heldFish() and not VH.storeHeld() then sleep(1); return end
if not (boat and VH.aboard(boat)) then
boat = VH.ensureBoat()
if not boat then sleep(3); return end
if VH.fuelShare(boat) <= 0.005 then VH.dry(boat); return end
setStatus("ขึ้นเรือ...")
if not VH.mount(boat) then VH.boardFail(); return end
VH.mountN = 0
end
if VH.fuelShare(boat) <= 0.005 then
VH.dry(boat)
return
end
local low = (Cfg.SeaRefuel and VH.fuelShare(boat) < 0.25 and (VH.fuelFail or 0) < 4) or VH.fuelTest
if VH.isFull(boat) or low or (VH.fuelShare(boat) < 0.2 and VH.hasCargo(boat)) then VH.goSell(boat); return end
local id = VH.spotFor(boat)
local p = boat.PrimaryPart.Position
if not (VH.spot and VH.spot.id == id and flat(VH.spot.at - p).Magnitude < 70) then
if not VH.mount(boat) then sleep(1); return end
local at = VH.target(id, p)
local names = { OpenSea = "ทะเลเปิด", RockIsland = "เกาะหิน", DeepSea = "ทะเลลึก", FarDeep = "ทะเลลึกไกล", KohTapu = "เกาะตาปูน" }
local ok, why = VH.sail(boat, at, "ออกเรือไป" .. (names[id] or id))
if not ok then
if VH.on() then setStatus("ออกเรือสะดุด (" .. tostring(why) .. ") ลองใหม่"); sleep(0.5) end
return
end
VH.spot = { id = id, at = boat.PrimaryPart.Position }
VH.failN, VH.aimI = 0, 1
end
if VH.seated(boat) then
if not VH.dismount(boat) then sleep(0.5); return end
end
if not VH.aboard(boat) then VH.mount(boat); return end
fishOnce()
end
local function bikePath(from, to)
for _, rad in ipairs({ 4, 2.5 }) do
local path = PathfindingService:CreatePath({ AgentRadius = rad, AgentHeight = 6, AgentCanJump = false, WaypointSpacing = 12,
Costs = { Water = math.huge } })
local ok = pcall(function() path:ComputeAsync(from, to) end)
if ok and path.Status == Enum.PathStatus.Success then return path:GetWaypoints() end
end
return nil
end
local function follow(bike, pts, radius, label, guard, road)
for i = 2, #pts do
local at = pts[i].Position
local last = i == #pts
local e = 60
if not last then
local a, b = flat(at - pts[i - 1].Position), flat(pts[i + 1].Position - at)
if a.Magnitude > 0.1 and b.Magnitude > 0.1 then
local dot = a.Unit:Dot(b.Unit)
e = dot > 0.95 and 60 or (dot > 0.8 and 32 or (dot > 0.5 and 18 or 10))
end
end
if last or flat(at - bike.PrimaryPart.Position).Magnitude > 6 then
local ok, why = VH.drive(bike, at, { radius = last and radius or (road and 9 or 6.5), stop = last and not road, endSpeed = (road and last and 22) or (not last and e) or nil,
from = pts[i - 1].Position, label = label, guard = guard, tries = road and 5 or 2 })
if not ok then return false, why end
end
end
return true
end
local NODE = {
P1S = Vector3.new(0, 0, 30), P1N = Vector3.new(0, 0, 400), S1 = Vector3.new(0, 0, 479), M1 = Vector3.new(0, 0, 620),
M2 = Vector3.new(0, 0, 760), M3 = Vector3.new(0, 0, 978), G5 = Vector3.new(75, 0, 978),
P2S = Vector3.new(418, 0, 30), P2N = Vector3.new(418, 0, 405), S2 = Vector3.new(418, 0, 515), E1 = Vector3.new(404, 0, 620),
E2 = Vector3.new(404, 0, 760), E3 = Vector3.new(404, 0, 900), G6 = Vector3.new(372, 0, 900),
W1 = Vector3.new(-398, 0, 620), W2 = Vector3.new(-418, 0, 640), W3 = Vector3.new(-418, 0, 1086),
B1 = Vector3.new(-432, 0, 1100), B2 = Vector3.new(-500, 0, 1111), B3 = Vector3.new(-555, 0, 1160),
}
local EDGE = { { "P1S", "P1N" }, { "P1N", "S1" }, { "S1", "M1" }, { "M1", "M2" }, { "M2", "M3" }, { "M3", "G5" }, { "P2S", "P2N" }, { "P2N", "S2" },
{ "S2", "E1" }, { "E1", "E2" }, { "E2", "E3" }, { "E3", "G6" }, { "M1", "E1" }, { "M1", "W1" }, { "W1", "W2" }, { "W2", "W3" },
{ "W3", "B1" }, { "B1", "B2" }, { "B2", "B3" } }
local function inDurian(p) local s = siteAt(p); return s ~= nil and s.id == "Garden_Durian" end
local function ramp(p)
if inDurian(p) then
return { { "G5", flat(p - NODE.G5).Magnitude }, { "G6", flat(p - NODE.G6).Magnitude } }, nil, 0
end
local best
for _, e in ipairs(EDGE) do
if e[2] ~= "G5" and e[2] ~= "G6" then
local a, b = NODE[e[1]], NODE[e[2]]
local ab = b - a
local t = math.clamp(flat(p - a):Dot(ab) / ab:Dot(ab), 0, 1)
local q = a + ab * t
local d = flat(p - q).Magnitude
if not best or d < best.d then best = { d = d, q = q, l = { { e[1], (q - a).Magnitude }, { e[2], (q - b).Magnitude } } } end
end
end
return best.l, best.q, best.d
end
VH.roadPlan = function(from, goal)
if from.X < -560 and from.Z > 1120 and goal.X < -560 and goal.Z > 1120 then return nil end
local src, sq, sd = ramp(from)
local dst, dq, dd = ramp(goal)
if sd > 130 or dd > 260 then return nil end
local dist, prev, done = {}, {}, {}
for _, x in ipairs(src) do dist[x[1]] = x[2] end
while true do
local u, ud
for k, v in pairs(dist) do if not done[k] and (not ud or v < ud) then u, ud = k, v end end
if not u then break end
done[u] = true
for _, e in ipairs(EDGE) do
local v = (e[1] == u and e[2]) or (e[2] == u and e[1]) or nil
if v then
local nd = ud + (NODE[u] - NODE[v]).Magnitude
if not dist[v] or nd < dist[v] then dist[v] = nd; prev[v] = u end
end
end
end
local best, bd
for _, x in ipairs(dst) do
local t = dist[x[1]] and dist[x[1]] + x[2]
if t and (not bd or t < bd) then best, bd = x[1], t end
end
if not best then return nil end
local pts = {}
local k = best
while k do table.insert(pts, 1, NODE[k]); k = prev[k] end
if dq then
if #pts >= 2 and (pts[#pts] - pts[#pts - 1]):Dot(dq - pts[#pts]) < 0 then table.remove(pts) end
table.insert(pts, dq)
end
if sq then
local d = pts[1] - sq
table.insert(pts, 1, d.Magnitude > 1 and sq + d.Unit * math.min(15, d.Magnitude / 2) or sq)
end
return pts, sq == nil
end
VH.rideLocal = function(bike, goal, radius, label, guard)
local root = bike.PrimaryPart
local stops = routeTo(root.Position, goal)
for si, stop in ipairs(stops) do
local rad = si == #stops and radius or 8
local fails = 0
while VH.on() and flat(stop - root.Position).Magnitude > rad do
if not VH.mount(bike) then return false, "mount" end
local from = root.Position
local to = stop
local open = inDurian(from) and inDurian(stop)
local pts = not open and bikePath(from, to) or nil
if not open and not pts and flat(stop - from).Magnitude > 45 then
local dir = flat(stop - from).Unit
for _, d in ipairs({ 180, 100, 50 }) do
for _, ang in ipairs({ 0, 25, -25, 55, -55, 90, -90 }) do
local q = from + rotY(dir, ang) * d
local sy = surfaceY(q.X, q.Z, from.Y)
if sy and not isWaterBelow(Vector3.new(q.X, sy + 3, q.Z)) then
pts = bikePath(from, Vector3.new(q.X, sy + 2, q.Z))
end
if pts then break end
end
if pts then break end
end
end
local ok, why
if pts and #pts >= 2 then ok, why = follow(bike, pts, rad, label, guard)
elseif open or flat(stop - from).Magnitude <= 60 then ok, why = VH.drive(bike, stop, { radius = rad, stop = true, label = label, guard = guard, tries = open and 4 or 2 })
else ok, why = false, "nopath"; sleep(0.8) end
if not ok then
if why == "guard" or why == "gone" then return false, why end
fails += 1
if fails >= 5 then return false, why end
sleep(0.2)
end
end
if not VH.on() then return false, "off" end
end
return true
end
VH.glide = function(m, goal, radius, label, guard)
if not VH.mount(m) then return false, "mount" end
if VH.unpin then VH.unpin(); VH.unpin = nil end
local root, seat = m.PrimaryPart, VH.seatOf(m)
refreshProbe(m)
local function floorAt(q)
local sea = seaY(q) + 1.2
local hit = workspace:Raycast(q + Vector3.new(0, 9, 0), Vector3.new(0, -70, 0), probe)
return math.max(hit and hit.Position.Y or sea, sea)
end
local h0 = workspace:Raycast(root.Position + Vector3.new(0, 1, 0), Vector3.new(0, -10, 0), probe)
local ride = h0 and math.clamp(root.Position.Y - h0.Position.Y, 1.2, 5) or 2.4
VH.seat, VH.thr, VH.str = seat, 0, 0
local pos, v, pulls, nSay, nProbe = root.Position, 0, 0, 0, 0
local look = flat(root.CFrame.LookVector)
look = look.Magnitude > 0.01 and look.Unit or Vector3.new(0, 0, -1)
local ok, why = false, "off"
while VH.on() do
VH.ghost(m, 0.3)
local dt = math.min(RunService.Heartbeat:Wait(), 0.05)
local h = hum()
if not (h and h.Health > 0 and root.Parent) or m:GetAttribute("Sunk") ~= nil then why = "gone"; break end
if h.SeatPart ~= seat then why = "seat"; break end
if guard and guard() then why = "guard"; break end
if (root.Position - pos).Magnitude > 14 then
pulls += 1
dbg("glide pull", { n = pulls, d = math.floor((root.Position - pos).Magnitude), x = math.floor(pos.X), z = math.floor(pos.Z) })
if pulls >= 4 then why = "pulled"; break end
pos, v = root.Position, 0
VH.ghost(m, 0.9)
sleep(0.6)
pos = root.Position
end
local to = flat(goal - pos)
local d = to.Magnitude
if d <= radius then ok, why = true, "ok"; break end
local now = os.clock()
if now > nProbe then nProbe = now + 1; refreshProbe(m) end
if label and now > nSay then nSay = now + 1; setStatus(("%s เหลือ %d studs"):format(label, math.floor(d / 10) * 10)) end
local dir = to.Unit
if Cfg.DurDodge and VH.foes then
if now > (VH.foeAt or 0) then VH.foeAt = now + 0.2; VH.foeList = VH.foes() end
local push = Vector3.zero
for _, o in ipairs(VH.foeList or {}) do
local off = flat(pos - o)
local fd = off.Magnitude
if fd < 60 and fd > 0.1 and off:Dot(dir) < 25 then
local sd = Vector3.new(-dir.Z, 0, dir.X)
if sd:Dot(off) < 0 then sd = -sd end
local w = (60 - fd) / 60
push += sd * (w * 1.5) + off.Unit * (w * 0.6)
end
end
VH.pushS = (VH.pushS or Vector3.zero):Lerp(push, math.min(1, dt * 3))
push = VH.pushS
if push.Magnitude > 0.02 and d > 25 then
local nd = dir + push
if nd.Magnitude > 0.1 then dir = nd.Unit end
end
end
local top = math.min(Cfg.BikeSpeed or 58, math.sqrt(2 * 30 * math.max(d - radius * 0.7, 0)) + 4)
v = math.min(v + 34 * dt, top)
look = look:Lerp(dir, math.min(1, dt * 7))
look = look.Magnitude > 0.05 and look.Unit or dir
local nxt = pos + dir * (v * dt)
local ty = floorAt(nxt) + ride
nxt = Vector3.new(nxt.X, pos.Y + math.clamp(ty - pos.Y, -26 * dt, 26 * dt), nxt.Z)
pos = nxt
root.CFrame = CFrame.lookAt(pos, pos + look)
root.AssemblyLinearVelocity = dir * v
root.AssemblyAngularVelocity = Vector3.zero
end
if root.Parent and (why == "ok" or why == "guard") then
local y = floorAt(pos) + ride + 0.2
pos = Vector3.new(pos.X, y, pos.Z)
local cf = CFrame.lookAt(pos, pos + look)
for _ = 1, 8 do
if not root.Parent then break end
VH.ghost(m, 0.3)
root.CFrame = cf
root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
RunService.Heartbeat:Wait()
end
end
VH.restoreCol()
VH.thr, VH.str = 0, 0
return ok, why
end
VH.ride = function(bike, goal, radius, label, guard)
local root = bike.PrimaryPart
if Cfg.BikeGhost and not (VH.noGhost and os.clock() < VH.noGhost) then
for _ = 1, 3 do
local ok, why = VH.glide(bike, goal, radius, label, guard)
if ok then return true end
if why == "pulled" then
VH.noGhost = os.clock() + 180
setStatus("เกมดึงรถกลับ ใช้ทางถนนแทน 3 นาที")
break
end
if why ~= "seat" then return false, why end
end
end
for try = 1, 4 do
if not VH.on() then return false, "off" end
local p = root.Position
local far = flat(goal - p).Magnitude
if far <= radius then return true end
local crossing = inDurian(p) ~= inDurian(goal)
local pts, inside
if far > 110 or crossing then pts, inside = VH.roadPlan(p, goal) end
if not pts then break end
if not VH.mount(bike) then return false, "mount" end
local ok, why = true, nil
if inside then ok, why = VH.rideLocal(bike, pts[1], 10, label, guard) end
if ok then
local w = { { Position = root.Position } }
for i, q in ipairs(pts) do if not (inside and i == 1) then table.insert(w, { Position = q }) end end
if #w >= 2 then ok, why = follow(bike, w, 10, label, guard, true) end
end
if ok then break end
if why == "guard" or why == "gone" then return false, why end
dbg("road", { try = try, why = why, x = math.floor(root.Position.X), z = math.floor(root.Position.Z) })
sleep(0.2)
end
return VH.rideLocal(bike, goal, radius, label, guard)
end
VH.ensureBike = function()
local r = hrp(); if not r then return nil end
local bike = VH.myBike()
if bike and flat(bike.PrimaryPart.Position - r.Position).Magnitude < 70 then return bike end
local post = VH.postPos("Motorbike")
if not post then setStatus("ยังไม่เจอแพของตัวเอง รอโหลด..."); return nil end
if flat(post - r.Position).Magnitude > 60 then
if not VH.resetHome() then
setStatus("กลับแพไปเรียกรถ...")
if not arrive(post + Vector3.new(0, 2, 0)) then return nil end
end
end
VH.approach(post, 8, 14)
setStatus("เรียกรถพ่วง...")
VH.summon("Motorbike")
local t = os.clock()
while VH.on() and os.clock() - t < 8 do
bike, r = VH.myBike(), hrp()
if bike and r and flat(bike.PrimaryPart.Position - r.Position).Magnitude < 90 then sleep(0.8); return VH.myBike() end
task.wait(0.25)
end
setStatus("เรียกรถไม่มา: " .. tostring(LP:GetAttribute("MotorbikeCallState") or "?"))
return nil
end
local function guardsNear(p, d)
if not Cfg.DurDodge then return false end
for _, o in ipairs(ownerPositions()) do if flatDist(o, p) < d then return true end end
return false
end
local function copPositions()
local l = {}
for _, tag in ipairs({ "PoliceNPC", "PoliceNPCVehicle" }) do
for _, n in ipairs(CollectionService:GetTagged(tag)) do
if n:IsDescendantOf(workspace) then
local p = n:IsA("Model") and ((n:FindFirstChild("HumanoidRootPart") or n.PrimaryPart) or n)
or n
p = posOf(p)
if p then table.insert(l, p) end
end
end
end
for _, pl in ipairs(Players:GetPlayers()) do
if pl ~= LP and pl:GetAttribute("PoliceOnDuty") == true and pl.Character then
local q = pl.Character:FindFirstChild("HumanoidRootPart")
if q then table.insert(l, q.Position) end
end
end
local f = vehicles()
for _, m in ipairs(f and f:GetChildren() or {}) do
if m:IsA("Model") and m.PrimaryPart and tostring(m:GetAttribute("VehicleType") or ""):sub(1, 6) == "Police" then
table.insert(l, m.PrimaryPart.Position)
end
end
return l
end
VH.foes = function()
local l = copPositions()
for _, o in ipairs(ownerPositions()) do table.insert(l, o) end
return l
end
local function copDist(p)
local b = math.huge
for _, q in ipairs(copPositions()) do b = math.min(b, flatDist(q, p)) end
return b
end
local function copsNear(p, d) return Cfg.DurDodge and copDist(p) < d end
local function stars() return num(LP:GetAttribute("WantedStars"), 0) end
local function threat()
local r, h = hrp(), hum()
if not (r and h) then return nil end
if VH.hp and h.Health < VH.hp - 1 then VH.hurtAt = os.clock() end
VH.hp = h.Health
if not Cfg.DurDodge then return nil end
local p = r.Position
local foot = h.SeatPart == nil
if VH.hurtAt and os.clock() - VH.hurtAt < 3 then return "โดนทำร้าย" end
if stars() > 0 and foot then return "ติดดาว" end
if copsNear(p, (stars() > 0 or LP:GetAttribute("ThiefTag") == true) and 90 or (foot and 60 or 35)) then return "ตำรวจมา" end
if guardsNear(p, foot and 42 or 26) then return "คนสวนมา" end
if foot and ownerSees(p, 0) then return "คนสวนเห็น" end
return nil
end
local function basketFull()
local cap = num(LP:GetAttribute("BasketCapacity"), num(OrchardCfg.Basket and OrchardCfg.Basket.capacity, 6))
return LP:GetAttribute("BasketStackFull") == true or num(LP:GetAttribute("BasketCount"), 0) >= cap
end
local function sizeRank(m)
local k = tostring(m:GetAttribute("SizeKey") or "")
if k:find("LARGE") or k:find("BIG") or k:find("GIANT") then return 3 end
if k:find("MEDIUM") then return 2 end
return 1
end
local function mutated(m)
local x = m:GetAttribute("Mutation")
return x ~= nil and x ~= "" and x ~= "Normal"
end
local function wanted(m)
local t = Cfg.DurType
if t == 2 then return mutated(m) end
if t == 3 then return sizeRank(m) == 3 end
if t == 4 then return sizeRank(m) == 2 end
if t == 5 then return sizeRank(m) == 1 end
return true
end
VH.nextDurian = function(from)
local best, bs, kind
VH.blockedN = 0
local function look(m, k, p)
if not p or m:GetAttribute("TreeType") ~= "Durian" or isBad(m.Name) or isGiantFruit(m, p) then return end
if siteAt(p) == nil or not wanted(m) then return end
if guardsNear(p, Cfg.DurAvoid) or copsNear(p, Cfg.CopAvoid) or (Cfg.DurDodge and ownerSees(p, 15)) then VH.blockedN += 1; return end
local s = flatDist(p, from)
if k == "drop" then s = s - 40 end
if Cfg.DurPrefer then s = s - (sizeRank(m) - 1) * 45 - (mutated(m) and 220 or 0) end
if not bs or s < bs then best, bs, kind = m, s, k end
end
local dr = workspace:FindFirstChild("OrchardDropped")
for _, m in ipairs(dr and dr:GetChildren() or {}) do
if m:IsA("Model") and m:FindFirstChild("Body") and not m:GetAttribute("Falling") then look(m, "drop", posOf(m)) end
end
local fr = workspace:FindFirstChild("OrchardFruit")
for _, m in ipairs(fr and fr:GetChildren() or {}) do
if m:IsA("Model") and m:GetAttribute("FruitId") and not m:GetAttribute("SackTc") and not m:GetAttribute("Cutting")
and not m:GetAttribute("ClimbCut") then look(m, "tree", fruitTip(m)) end
end
return best, kind
end
local function basketPos(bike)
local b = bike.Parent and basketOf(bike)
return b and b.WorldPosition or nil
end
local function putBasket(bike)
if LP:GetAttribute("Carrying") ~= "Fruit" then return true end
VH.approach(function() return basketPos(bike) end, 7.5, 8)
local r = call("PutInBasket")
if not okRes(r) and tostring(keyOf(r)):find("TOO_FAR", 1, true) then
VH.approach(function() return basketPos(bike) end, 4.5, 5)
r = call("PutInBasket")
end
if not okRes(r) then dbg("basket", r); return false end
local t = os.clock()
while Alive and LP:GetAttribute("Carrying") == "Fruit" and os.clock() - t < 1.5 do task.wait(0.05) end
return true
end
local function awayFrom(p)
local push = Vector3.zero
for _, l in ipairs({ ownerPositions(), copPositions() }) do
for _, o in ipairs(l) do
local v = flat(p - o)
if v.Magnitude < 180 and v.Magnitude > 0.1 then push += v.Unit * (180 - v.Magnitude) end
end
end
return push.Magnitude > 0.1 and push.Unit or nil
end
local function dangerDist(p)
local b = copDist(p)
for _, o in ipairs(ownerPositions()) do b = math.min(b, flatDist(o, p) + 30) end
return b
end
local HIDE = { NODE.M2, Vector3.new(-200, 0, 620), Vector3.new(-418, 0, 860), NODE.E2, Vector3.new(418, 0, 300), Vector3.new(0, 0, 300) }
VH.escape = function(bike, why)
if Cutting then Cutting = false; call(RE.CancelCut) end
setStatus("⚠ " .. tostring(why or "อันตราย") .. " ขับหนี!")
local r = hrp()
dbg("escape", { why = why, owner = (function()
local b = 9999
for _, o in ipairs(ownerPositions()) do if r then b = math.min(b, flatDist(o, r.Position)) end end
return math.floor(b)
end)(), cop = r and math.floor(math.min(copDist(r.Position), 9999)) or -1, stars = stars() })
if LP:GetAttribute("Carrying") == "Fruit" and basketFull() then call("PutDown") end
if not VH.mount(bike) then
if not VH.held() then
local rr = hrp()
local d = rr and awayFrom(rr.Position)
if d then VH.approach(rr.Position + d * 40, 5, 2.5) end
end
return false
end
local root = bike.PrimaryPart
local d = awayFrom(root.Position)
if d and not Cfg.BikeGhost then
refreshProbe(bike)
local go = clearDir(root.Position, d, 34, 3, root.Position.Y)
if go then VH.drive(bike, root.Position + go * 45, { radius = 12, endSpeed = 55, tries = 0 }) end
end
local t0, calm = os.clock(), 0
while VH.on() and os.clock() - t0 < 150 do
if VH.held() or not VH.seated(bike) then return false end
local p = root.Position
local hunted = stars() > 0
local ghost = Cfg.BikeGhost and not (VH.noGhost and os.clock() < VH.noGhost)
if hunted and num(LP:GetAttribute("BasketCount"), 0) > 0 then VH.sellNow = true; return true end
if ghost and not hunted then
if VH.nextDurian(p) then return true end
local best, bs
for _, q in ipairs({ Vector3.new(0, 0, 940), Vector3.new(405, 0, 960), Vector3.new(0, 0, 800), Vector3.new(405, 0, 800), Vector3.new(0, 0, 1070) }) do
local sc = flatDist(q, p) + (dangerDist(q) < 100 and 1000 or 0)
if not bs or sc < bs then best, bs = q, sc end
end
VH.ride(bike, best, 10, "ออกไปรอนอกสวน")
return true
end
if hunted and ghost then
local A, B = Vector3.new(760, 0, 900), Vector3.new(760, 0, 1250)
local k = 0
while VH.on() and stars() > 0 and os.clock() - t0 < 140 do
k += 1
local ok = VH.glide(bike, k % 2 == 1 and A or B, 10, ("หนีตำรวจออกทะเล รอดาวหาย (%d ดาว)"):format(stars()))
if not ok then return false end
end
VH.glide(bike, NODE.E2, 12, "กลับขึ้นฝั่ง")
break
end
if dangerDist(p) < (hunted and 130 or 110) or inDurian(p) then
calm = 0
local best, bs
for _, q in ipairs(HIDE) do
local far = flatDist(q, p)
if far > 60 then
local sc = math.min(dangerDist(q), 400) - far * 0.15
if not bs or sc > bs then best, bs = q, sc end
end
end
if best then VH.ride(bike, groundPoint(best.X, best.Z, 20), 14, hunted and "หนีตำรวจ" or "ขับหนี") else sleep(0.5) end
else
calm += 0.25
setStatus(hunted and ("ซ่อนตัว รอดาวหาย (%d ดาว)"):format(stars()) or "รอคนสวนเดินห่าง...")
if not hunted and calm >= 1.5 then break end
task.wait(0.25)
end
end
return true
end
VH.steal = function(bike, m, kind)
local name = m.Name
local tip = kind == "drop" and posOf(m) or fruitTip(m)
if not tip then return end
local base = groundBelow(tip) or tip
local p = bike.PrimaryPart.Position
if flatDist(p, base) > 20 then
local away = flat(p - base)
away = away.Magnitude > 1 and away.Unit or Vector3.new(1, 0, 0)
local park = groundPoint(base.X + away.X * 6, base.Z + away.Z * 6, base.Y)
local ok, why = VH.ride(bike, park, 13, "ขี่รถเข้าสวนทุเรียน", function()
if guardsNear(tip, 55) or copsNear(tip, 65) or stars() > 0 then return true end
return threat() == "โดนทำร้าย"
end)
if not ok then
if why == "guard" then
badFruit[name] = os.clock() + 20
local w = threat()
if w then VH.escape(bike, w) end
else
badFruit[name] = os.clock() + 60
end
return
end
end
if not m.Parent then return end
if Cfg.DurDodge and (guardsNear(tip, 70) or copsNear(tip, 80) or ownerSees(tip, 5)) then
setStatus("คนสวน/ตำรวจอยู่ใกล้ต้นนี้ ข้ามไปก่อน")
badFruit[name] = os.clock() + 15
local w = threat()
if w then VH.escape(bike, w) end
return
end
if not VH.dismount(bike) then return end
if kind == "tree" then
local need = toolFor("Durian")
if not findTool(function(x) return x:GetAttribute("HarvestTool") == need end) then
setStatus("ไม่มี " .. need .. " (ไม้สอย) ใน Backpack"); sleep(4); return
end
local reach = reachOf("Durian")
local r = hrp(); if not r then return end
if ((r.Position + Vector3.new(0, 1.5, 0)) - tip).Magnitude > reach - 1.5 then
VH.approach(function()
local rr = hrp()
if rr and ((rr.Position + Vector3.new(0, 1.5, 0)) - tip).Magnitude <= reach - 2 then return rr.Position end
return Vector3.new(tip.X, r.Position.Y, tip.Z)
end, 3.5, 6)
end
r = hrp()
if not r or ((r.Position + Vector3.new(0, 1.5, 0)) - tip).Magnitude > reach then badFruit[name] = os.clock() + 60; return end
stopWalking()
equip(function(x) return x:GetAttribute("HarvestTool") == need end)
setStatus("สอยทุเรียน...")
local res = call(RE.StartCut, name)
if not okRes(res) then setStatus("สอยไม่ได้: " .. keyOf(res)); badFruit[name] = os.clock() + 30; return end
Cutting = true
local tEnd = os.clock() + (tonumber(res.args and res.args.cutTime) or 3) + 0.12
while VH.on() and os.clock() < tEnd do
local w = threat()
if w then badFruit[name] = os.clock() + 30; VH.escape(bike, w); return end
task.wait(0.06)
end
if not VH.on() then Cutting = false; task.spawn(call, RE.CancelCut); return end
local fin = call(RE.FinishCut, name)
Cutting = false
if not okRes(fin) then setStatus("สอยไม่สำเร็จ: " .. keyOf(fin)); badFruit[name] = os.clock() + 30; return end
local dr = workspace:FindFirstChild("OrchardDropped")
local t0, d = os.clock(), nil
while VH.on() and os.clock() - t0 < 5 do
d = dr and dr:FindFirstChild(name)
if d and not d:GetAttribute("Falling") then break end
local w = threat()
if w then VH.escape(bike, w); return end
task.wait(0.06)
end
if not d then return end
m = d
end
unequipAll()
VH.approach(function() return m.Parent and posOf(m) or nil end, 5, 6)
do local w = threat(); if w then VH.escape(bike, w); return end end
local res = call(RE.PickUpFruit, name)
if not okRes(res) then badFruit[name] = os.clock() + 30; setStatus("เก็บไม่ได้: " .. keyOf(res)); return end
Stats.fruit += 1
local t = os.clock()
while Alive and LP:GetAttribute("Carrying") ~= "Fruit" and os.clock() - t < 1.2 do task.wait(0.05) end
do local w = threat(); if w then VH.escape(bike, w); return end end
setStatus("ใส่ทุเรียนลงตะกร้ารถ...")
if not putBasket(bike) then VH.sellNow = true end
end
VH.sellFruit = function(bike)
setStatus("ขับไปขายทุเรียน...")
local fb = BUYER.fallback or Vector3.new(-670, 12, 1272)
local goal = buyerPos() or fb
if flatDist(bike.PrimaryPart.Position, goal) > 14 then
local ok, why = VH.ride(bike, goal, 11, "ขับไปโรงรับซื้อ")
if not ok then setStatus("ไปโรงรับซื้อไม่ถึง (" .. tostring(why) .. ")"); sleep(1); return false end
local p = buyerPos()
if p and flatDist(bike.PrimaryPart.Position, p) > 16 then VH.ride(bike, p, 11, "ขับไปโรงรับซื้อ") end
end
VH.dismount(bike)
local before, any, miss = money(), false, 0
for _ = 1, 16 do
if not VH.on() then break end
local n = num(LP:GetAttribute("BasketCount"), 0)
local carrying = LP:GetAttribute("Carrying")
if n <= 0 and carrying ~= "Fruit" then break end
if carrying ~= "Fruit" then
VH.approach(function() return basketPos(bike) end, 7.5, 8)
local r = call("TakeFromBasket")
if not okRes(r) then dbg("take", r); miss += 1 end
sleep(0.25)
end
local at = buyerPos()
local r0 = hrp()
if at and r0 and (at - r0.Position).Magnitude > 12 then VH.approach(at, 9, 10) end
call(RE.QuoteFruit)
sleep(0.2)
local s = call(RE.SellFruit)
if okRes(s) then any = true else dbg("sellFruit", s); miss += 1 end
if miss >= 4 then break end
sleep(0.25)
end
VH.sellNow = false
if any then
Stats.sold += 1
Stats.trips = (Stats.trips or 0) + 1
setStatus(("ขายทุเรียนแล้ว +฿%d"):format(math.max(0, money() - before)))
else
setStatus("ขายทุเรียนไม่สำเร็จ (ดู log)")
sleep(3)
end
return any
end
VH.durianOnce = function()
Cfg._onBoat = true
if LP:GetAttribute("Jailed") == true or LP:GetAttribute("InJail") == true then setStatus("ติดคุกอยู่ รอ..."); sleep(3); return end
if onShift() then setStatus("อยู่ในกะกรีดยาง ออกกะก่อน"); sleep(3); return end
if heldFish() then setStatus("ถือปลาอยู่ วางปลาก่อน"); sleep(2); return end
local h = hum()
if not (h and h.Health > 0 and hrp()) then sleep(0.5); return end
if Cfg.DurStopQuota and tonumber(LP:GetAttribute("OrchardQuotaLeft")) == 0 and num(LP:GetAttribute("BasketCount"), 0) == 0 then
setStatus("โควตาทุเรียนวันนี้หมดแล้ว หยุดโหมดนี้")
Cfg.AutoDurian = false
VH.stop(); paintToggles()
return
end
if VH.held() then setStatus("โดนจับ/ล้มอยู่ รอ..."); sleep(1); return end
local bike = VH.ensureBike()
if not bike then sleep(3); return end
local mine = VH.seated(bike)
local w = threat()
local ghost = Cfg.BikeGhost and not (VH.noGhost and os.clock() < VH.noGhost)
local ride = ghost and mine and stars() == 0 and w ~= "โดนทำร้าย"
if (w or stars() > 0) and not ride and not (VH.sellNow and mine) then VH.escape(bike, w or "ติดดาว"); return end
if LP:GetAttribute("Carrying") == "Fruit" and not mine and not basketFull() then putBasket(bike) end
if num(LP:GetAttribute("BasketCount"), 0) <= 0 and LP:GetAttribute("Carrying") ~= "Fruit" then VH.sellNow = false end
if basketFull() or VH.sellNow then VH.sellFruit(bike); return end
if Cfg.SeaRefuel and VH.fuelShare(bike) < 0.3 and not (VH.fuelTry and os.clock() - VH.fuelTry < 120) then
VH.fuelTry = os.clock()
local pump, pd = nearestPump()
local at = pump and pd < 400 and pump.at or groundPoint(219, 591, 20)
if VH.ride(bike, at, 9, "ไปเติมน้ำมันรถ") and VH.dismount(bike) then pcall(VH.refuel, bike) end
return
end
local m, kind = VH.nextDurian(bike.PrimaryPart.Position)
if not m then
local p = bike.PrimaryPart.Position
local far = flatDist(p, Vector3.new(222, 0, 978)) > 260
if far then
VH.ride(bike, groundPoint(0, 940, 20), 12, "ขี่รถไปสวนทุเรียน", threat)
return
end
VH.idle = (VH.idle or 0) + 1
if VH.idle > 12 and num(LP:GetAttribute("BasketCount"), 0) > 0 then VH.idle = 0; VH.sellNow = true; return end
if siteAt(p) then
if VH.mount(bike) then VH.escape(bike, "ไม่มีลูกที่ปลอดภัย") end
return
end
VH.mount(bike)
setStatus((VH.blockedN or 0) > 0 and ("มีทุเรียน %d ลูก รอคนสวน/ตำรวจเดินห่าง..."):format(VH.blockedN) or "รอทุเรียนออกลูก...")
sleep(1)
return
end
VH.idle = 0
VH.steal(bike, m, kind)
end
table.insert(Threads, task.spawn(function()
local tug
while Alive do
if Cfg.AutoCuff and LP:GetAttribute("CuffTugRole") == "thief" and LP:GetAttribute("CuffTugGame") ~= "pull" then
tug = tug or safeRequire(Shared:FindFirstChild("CuffTug"))
if tug and tug.tap then pcall(tug.tap) end
task.wait(0.11 + math.random() * 0.05)
else
task.wait(0.2)
end
end
end))
do
local last = money()
Stats.earn, Stats.farmSecs = 0, 0
track(LP:GetAttributeChangedSignal("Money"):Connect(function()
local m = money()
if m > last then Stats.earn += m - last end
last = m
end))
table.insert(Threads, task.spawn(function()
while Alive do
local dt = task.wait(1)
for _, k in ipairs(MAIN_MODES) do if Cfg[k] then Stats.farmSecs += dt; break end end
end
end))
end
VH.perHour = function()
if num(Stats.farmSecs, 0) < 60 then return nil end
return math.floor(Stats.earn / Stats.farmSecs * 3600)
end
end
Cfg._initVH()
Cfg.AIBubble, Cfg.AIWatch = true, true
Cfg._initAI = function()
local AI = { st = {}, ev = {}, seen = {}, pos = nil, movedAt = os.clock(), changedAt = os.clock(), born = os.clock() }
Cfg._AI = AI
local VH = Cfg._VH
Cfg._stAdd = function(s)
AI.changedAt = os.clock()
table.insert(AI.st, { t = os.clock(), s = tostring(s) })
if #AI.st > 90 then table.remove(AI.st, 1) end
end
Cfg._evAdd = function(tag, v)
if tag:sub(1, 5) == "claim" or tag:sub(1, 5) == "Daily" or tag:sub(1, 5) == "Quest" or tag:sub(1, 4) == "Mail" then return end
table.insert(AI.ev, { t = os.clock(), tag = tag, v = v })
if #AI.ev > 90 then table.remove(AI.ev, 1) end
end
local function attr(n) return LP:GetAttribute(n) end
local function anum(n) return tonumber(attr(n)) or 0 end
local function has(f) return type(f) == "function" end
local function context()
local c = { now = os.clock() }
for _, k in ipairs(MAIN_MODES) do if Cfg[k] then c.mode = k end end
if c.mode ~= AI.mode then AI.mode, AI.modeAt = c.mode, c.now end
c.boat = VH.myBoat()
c.fuel = c.boat and VH.fuelShare(c.boat)
c.crate = c.boat and (tonumber(c.boat:GetAttribute("CrateFish")) or 0) or 0
c.cap = c.boat and (tonumber(c.boat:GetAttribute("CrateCap")) or 0) or 0
c.bn, c.bc = anum("BucketCount"), anum("BucketCap")
c.money = money()
c.idle = c.now - AI.changedAt
c.still = c.now - AI.movedAt
c.last = AI.st[#AI.st] and AI.st[#AI.st].s or ""
c.st = function(pat, sec)
local n, last = 0, nil
for i = #AI.st, 1, -1 do
local x = AI.st[i]
if c.now - x.t > sec then break end
if x.s:find(pat, 1, true) then n += 1; last = last or x.s end
end
return n, last
end
c.ev = function(tag, sec, pred)
local n, last = 0, nil
for i = #AI.ev, 1, -1 do
local x = AI.ev[i]
if c.now - x.t > sec then break end
if x.tag == tag and (not pred or pred(x.v)) then n += 1; last = last or x.v end
end
return n, last
end
return c
end
local function setFix(th, en, tbl, extra)
return { th = th, en = en, fn = function()
for k, v in pairs(tbl) do Cfg[k] = v end
if extra then extra() end
paintToggles()
end }
end
local function startSea()
for _, k in ipairs(MAIN_MODES) do if k ~= "AutoSea" and Cfg[k] then Cfg[k] = false; if AI.stopMode then pcall(AI.stopMode, k) end end end
Cfg.SeaRefuel, Cfg.SeaTow, Cfg.SeaReset, Cfg.AutoBucket, Cfg.AntiAFK = true, true, true, true, true
Cfg.SeaSpot, Cfg.FishMinPrice = 1, 0
VH.sellFail, VH.fuelFail, VH.dryFail, VH.lvCap, VH.spot, VH.forceSell = 0, 0, 0, nil, nil, nil
Cfg.AutoSea = true
paintToggles()
end
local function seaFix() return { th = "เปิดโหมดออกเรือครบชุด", en = "Start full Sea Farm", fn = startSea } end
AI.rescue = function()
local mode
for _, k in ipairs(MAIN_MODES) do if Cfg[k] then mode = k end end
if mode then Cfg[mode] = false; if AI.stopMode then pcall(AI.stopMode, mode) end end
paintToggles()
pcall(function() VH.release() end)
stopHover()
VH.sellFail, VH.fuelFail, VH.dryFail, VH.lvCap, VH.spot, VH.noGhost = 0, 0, 0, nil, nil, nil
Cfg._moveBusy = false
task.wait(2.5)
local h = hum()
if h then h.Sit = false; h:ChangeState(Enum.HumanoidStateType.GettingUp) end
task.wait(0.5)
if mode and Alive then Cfg[mode] = true; paintToggles() end
AI.movedAt, AI.changedAt = os.clock(), os.clock()
end
local function rescueFix() return { th = "กู้ตัวละคร + เริ่มใหม่", en = "Unstick + restart mode", fn = AI.rescue } end
local R_ = {}
local function rule(id, topics, fn) table.insert(R_, { id = id, topics = topics, fn = fn }) end
rule("jail", "sell fuel walk fish durian", function()
if attr("Jailed") == true or attr("InJail") == true then return { sev = 2,
title = { "ติดคุกอยู่", "You are in jail" },
cause = { "โดนตำรวจจับ เกมไม่ให้ทำอะไรจนกว่าจะพ้นโทษ", "Arrested, the game blocks everything until release" },
how = { "รอพ้นโทษ สคริปต์จะทำต่อเอง", "Wait, the script continues by itself" } } end
end)
rule("shift", "sell fuel fish durian walk", function(c)
if c.mode and c.mode ~= "AutoRubber" and onShift() then return { sev = 3,
title = { "ยังอยู่ในกะกรีดยาง", "Still on a rubber shift" },
cause = { "ระหว่างเข้ากะ เกมล็อกตกปลา ขายของ และออกเรือ", "The game blocks fishing, selling and boats during a shift" },
how = { "ออกจากกะที่โต๊ะรับงานกรีดยางก่อน แล้วเปิดโหมดนี้ใหม่", "Leave the shift at the rubber desk, then turn the mode on again" } } end
end)
rule("police", "sell fuel fish durian", function()
if attr("PoliceOnDuty") == true then return { sev = 3,
title = { "กำลังเข้าเวรตำรวจ", "You are on police duty" },
cause = { "ตำรวจเข้าเวรขายปลา หยิบหัวจ่ายน้ำมัน หรือขโมยทุเรียนไม่ได้", "On-duty police can't sell, use pumps or steal" },
how = { "ออกเวรที่สถานีตำรวจก่อน", "Go off duty at the station first" } } end
end)
rule("err", "sell fuel walk fish durian hop other", function(c)
local n, last = c.st("error", 300)
if n > 0 then return { sev = 3, dev = true,
title = { "สคริปต์เจอข้อผิดพลาดในโค้ด", "The script hit a code error" },
cause = { "ข้อความ: " .. last:sub(1, 140), "Message: " .. last:sub(1, 140) },
how = { "ข้อนี้แก้เองไม่ได้ กดคัดลอกรายงานส่งให้ผู้พัฒนา", "You can't fix this one, copy the report and send it to the developer" } } end
end)
rule("nomode", "sell fuel fish durian", function(c)
if not c.mode then return { sev = 2,
title = { "ยังไม่ได้เปิดโหมดฟาร์ม", "No farm mode is on" },
cause = { "สคริปต์รออยู่เฉย ๆ เพราะไม่มีโหมดหลักเปิดอยู่", "Nothing runs because no main mode is on" },
how = { "กดปุ่มด้านล่างเพื่อเริ่มออกเรือ หรือเลือกโหมดอื่นจากแท็บซ้าย", "Tap below to start the Sea Farm, or pick a mode from the left tabs" }, fixes = { seaFix() } } end
end)
rule("sell_off", "sell", function(c)
if c.mode == "AutoFish" and not Cfg.AutoSell then
local full = c.bc > 0 and c.bn >= c.bc
return { sev = full and 3 or 2,
title = { "สวิตช์ \"ขายเมื่อถังเต็ม\" ปิดอยู่", "\"Auto Sell When Full\" is off" },
cause = { ("Auto Farm Fish จะไม่ไปขายให้ ถ้าไม่เปิดสวิตช์นี้ (ถัง %d/%d)"):format(c.bn, c.bc), ("Auto Farm Fish won't sell without it (bucket %d/%d)"):format(c.bn, c.bc) },
how = { "แท็บ 🎣 ตกปลา → เปิด \"ขายเมื่อถังเต็ม\" หรือใช้โหมดออกเรือซึ่งขายให้เองและได้เงินมากกว่า", "Fishing tab → turn on \"Auto Sell When Full\", or use Sea Farm which sells by itself" },
fixes = { setFix("เปิดขายเมื่อถังเต็ม", "Turn on auto sell", { AutoSell = true }), seaFix() } }
end
end)
rule("sell_wait", "sell", function(c)
if c.mode == "AutoSea" and c.boat and not VH.isFull(c.boat) and c.st("ขายไม่", 240) == 0 then
return { sev = 1,
title = { "ยังไม่ถึงเวลาขาย", "Not time to sell yet" },
cause = { ("ขายเมื่อลังเรือ%sเต็ม ตอนนี้ลัง %d/%d ถัง %d/%d"):format(hasBucket() and "และถัง" or "", c.crate, c.cap, c.bn, c.bc),
("Sells when the crate%s full. Now crate %d/%d, bucket %d/%d"):format(hasBucket() and " and bucket are" or " is", c.crate, c.cap, c.bn, c.bc) },
how = { "ไม่ต้องทำอะไร พอเต็มจะขับกลับไปขายเอง · อยากขายเลยกดปุ่มด้านล่าง", "Nothing to do, it returns when full. Tap below to sell now" },
fixes = { { th = "กลับไปขายเลย", en = "Sell now", fn = function() VH.forceSell = true end } } }
end
end)
rule("sell_price", "sell fish", function(c)
local rel = tonumber(Stats.released) or 0
if (tonumber(Cfg.FishMinPrice) or 0) > 0 and rel >= 5 and rel > Stats.caught * 0.6 then return { sev = 2,
title = { "ตั้งราคาขั้นต่ำสูงไป ปลาถูกปล่อยเกือบหมด", "Minimum price is too high, most fish are released" },
cause = { ("ตั้งไว้ ฿%d ปล่อยไปแล้ว %d จาก %d ตัว ลังเลยไม่เต็มสักที"):format(Cfg.FishMinPrice, rel, Stats.caught), ("Set to ฿%d, released %d of %d, so the crate never fills"):format(Cfg.FishMinPrice, rel, Stats.caught) },
how = { "แท็บตกปลา → ลด \"ปล่อยปลาที่ราคาต่ำกว่า\"", "Fishing tab → lower \"Release Fish Cheaper Than\"" },
fixes = { setFix("เก็บปลาทุกตัว", "Keep all fish", { FishMinPrice = 0 }) } } end
end)
rule("sell_fail", "sell", function(c)
local far, fv = c.ev("market far", 400)
local sa, sv = c.ev("sale start", 400)
local sb, sw = c.ev("sale confirm", 400)
local cl, cv = c.ev("crate lift", 400)
local bad = c.st("ขายไม่สำเร็จ", 400) + c.st("ไปแม่ค้าปลาไม่ถึง", 400) + c.st("หาแม่ค้าปลาไม่เจอ", 400)
if far + sa + sb + cl + bad == 0 then return nil end
local many = far + sa + sb + cl + bad >= 3
local th, en = "ไปถึงร้านแต่ขายไม่ผ่าน", "Reached the shop but the sale failed"
if far > 0 then th, en = "ลงจากเรือแล้วเดินไปไม่ถึงหน้าร้าน", "Couldn't reach the counter after docking"
elseif cl > 0 then th, en = "ยกลังปลาบนเรือไม่ได้ (" .. tostring(type(cv) == "table" and cv.key or "?") .. ")", "Couldn't lift the crate (" .. tostring(type(cv) == "table" and cv.key or "?") .. ")"
elseif sa > 0 then th, en = "แม่ค้าไม่รับลัง (" .. keyOf(sv) .. ")", "The buyer refused (" .. keyOf(sv) .. ")"
elseif sb > 0 then th, en = "กดยืนยันขายไม่ผ่าน (" .. keyOf(sw) .. ")", "Sale confirm failed (" .. keyOf(sw) .. ")" end
return { sev = many and 3 or 2, dev = many,
title = { "ขายปลาไม่สำเร็จ", "Selling failed" }, cause = { th, en },
how = { many and "กดกู้ตัวละครลองใหม่ 1 ครั้ง ถ้ายังไม่ขาย ส่งรายงานให้ผู้พัฒนา" or "สคริปต์จะลองอีกท่าให้เอง รอดูอีกรอบ",
many and "Try Unstick once. Still failing? Send the report to the developer" or "The script tries the other pier by itself, wait one more trip" },
fixes = { rescueFix() } }
end)
rule("sell_left", "sell", function(c)
local n, v = c.ev("left over", 900)
if n == 0 then return nil end
return { sev = n >= 2 and 3 or 2, dev = n >= 2, title = { "ขายปลาไม่หมดลำ", "Some fish were left on the boat" },
cause = { ("เหลือในลัง %s ตัว แขวนข้างเรือ %s ตัว (เรือ Lv%s)"):format(tostring(v.n), tostring(v.tied), tostring(v.lv)), ("%s left in the crate, %s tied (boat Lv%s)"):format(tostring(v.n), tostring(v.tied), tostring(v.lv)) },
how = { "กดกลับไปขายเลย ถ้ายังเหลืออีก ส่งรายงานให้ผู้พัฒนา", "Tap Sell now. If some are still left, send the report" },
fixes = { { th = "กลับไปขายเลย", en = "Sell now", fn = function() VH.forceSell = true end } } }
end)
rule("sell_hand", "sell fish", function(c)
if c.st("มือเต็ม", 60) > 0 then return { sev = 3,
title = { "ถือปลาค้างอยู่ในมือ", "Holding a fish with nowhere to put it" },
cause = { "ปลาตัวใหญ่ใส่ถังไม่ได้ และไม่ได้เปิดขาย/ปล่อย เลยตกต่อไม่ได้", "The fish doesn't fit the bucket and selling/releasing is off" },
how = { "เปิด \"ขายเมื่อถังเต็ม\" หรือ \"ปล่อยปลาตัวใหญ่\"", "Turn on \"Auto Sell\" or \"Release Big Fish\"" },
fixes = { setFix("เปิดขายอัตโนมัติ", "Turn on auto sell", { AutoSell = true }), setFix("ปล่อยปลาตัวใหญ่", "Release big fish", { ReleaseBig = true }) } } end
end)
rule("fuel_off", "fuel", function(c)
if not Cfg.SeaRefuel and (c.mode == "AutoSea" or c.mode == "AutoDurian" or not c.mode) then return { sev = (c.fuel and c.fuel < 0.3) and 3 or 2,
title = { "สวิตช์ \"เติมน้ำมันอัตโนมัติ\" ปิดอยู่", "\"Auto Refuel\" is off" },
cause = { "ปิดไว้ สคริปต์เลยไม่แวะปั๊ม", "It's off, so the script never stops at the pump" },
how = { "แท็บ 🎣 ตกปลา → เปิด \"เติมน้ำมันอัตโนมัติ\"", "Fishing tab → turn on \"Auto Refuel\"" },
fixes = { setFix("เปิดเติมน้ำมัน", "Turn on refuel", { SeaRefuel = true }, function() VH.dryFail, VH.fuelFail, VH.warnFuel = 0, 0, nil end) } } end
end)
rule("fuel_mode", "fuel", function(c)
if c.mode and c.mode ~= "AutoSea" and c.mode ~= "AutoDurian" then return { sev = 1,
title = { "โหมดนี้ไม่มีเติมน้ำมัน", "This mode doesn't refuel" },
cause = { "เติมน้ำมันทำงานเฉพาะโหมดออกเรือ กับ ขโมยทุเรียนด้วยรถ", "Refuel only runs in Sea Farm and Durian Run" },
how = { "ถ้าอยากให้เติมเอง ให้ใช้โหมดออกเรือ", "Use Sea Farm if you want automatic refuel" }, fixes = { seaFix() } } end
end)
rule("fuel_money", "fuel", function(c)
if c.money < 300 and c.fuel and c.fuel < 0.6 then return { sev = 3,
title = { "เงินไม่พอเติมน้ำมัน", "Not enough money for fuel" },
cause = { ("เหลือเงิน ฿%d การเติมใช้เงินในเกม"):format(c.money), ("You have ฿%d, fuel costs in-game money"):format(c.money) },
how = { "ขายปลาก่อน หรือใช้ Auto Farm Fish ตกปลาบนแพหาเงินก่อน", "Sell fish first, or use Auto Farm Fish on your raft to earn some" },
fixes = { { th = "กลับไปขายเลย", en = "Sell now", fn = function() VH.forceSell = true end } } } end
end)
rule("fuel_fail", "fuel", function(c)
local n, v = c.ev("refuel", 600, function(x) return type(x) == "table" and x.why ~= nil end)
local okn = c.ev("refuel ok", 600)
if n == 0 or okn > 0 then return nil end
local why = tostring(v.why)
local th, en = "เติมไม่ติด (" .. why .. ")", "Refuel failed"
if why:find("หยิบ", 1, true) then th, en = "หยิบหัวจ่ายไม่ได้ มีคนใช้ตู้อยู่ หรือตัวรันกดปุ่มในเกมไม่ได้", "Couldn't grab the hose: pump busy, or your executor can't press the prompt"
elseif why:find("จ่อ", 1, true) then th, en = "หยิบหัวจ่ายได้แล้ว แต่ยืนไม่ถึงฝาถังเรือ", "Got the hose but couldn't reach the fuel cap"
elseif why:find("ไกล", 1, true) then th, en = "เรือจอดไกลปั๊มเกินความยาวสาย", "The boat is parked too far for the hose"
elseif why:find("โหลด", 1, true) then th, en = "แผนที่ยังโหลดปั๊มไม่ขึ้น (เน็ต/เครื่องช้า)", "The pump hasn't loaded yet (slow device or network)" end
local many = n >= 3
return { sev = many and 3 or 2, dev = many, title = { "เติมน้ำมันไม่สำเร็จ " .. n .. " ครั้ง", "Refuel failed " .. n .. " time(s)" }, cause = { th, en },
how = { many and "ลองกดกู้ตัวละคร ถ้ายังไม่ได้ เติมเองที่ปั๊มก่อน 1 ครั้ง แล้วส่งรายงานให้ผู้พัฒนา" or "สคริปต์จะลองซ้ำและเปลี่ยนท่าให้เอง",
many and "Try Unstick. If it still fails, fill up by hand once and send the report" or "The script retries and switches pier by itself" },
fixes = { rescueFix() } }
end)
rule("fuel_dry", "fuel walk", function(c)
if c.fuel and c.fuel <= 0.005 then return { sev = 3,
title = { "เรือน้ำมันหมด", "The boat is out of fuel" },
cause = { Cfg.SeaTow and "น้ำมัน 0% เรือขยับไม่ได้ รอลุงเรือลากหรือเติมที่ปั๊ม" or "น้ำมัน 0% และปิดสวิตช์เรียกเรือลากไว้ เลยกลับเองไม่ได้", Cfg.SeaTow and "0% fuel, waiting for the tow or the pump" or "0% fuel and the tow switch is off" },
how = { "เปิด \"เติมน้ำมันอัตโนมัติ\" และ \"เรียกลุงเรือลาก\" (เสียเงินในเกม)", "Turn on \"Auto Refuel\" and \"Pay Tow\" (costs in-game money)" },
fixes = { setFix("เปิดทั้งสองอย่าง", "Turn both on", { SeaRefuel = true, SeaTow = true }, function() VH.dryFail, VH.towAsk = 0, nil end) } } end
end)
rule("fuel_fine", "fuel", function(c)
if c.mode == "AutoSea" and Cfg.SeaRefuel and c.fuel and c.fuel >= 0.6 then return { sev = 1,
title = { ("น้ำมันยังพอ %d%%"):format(math.floor(c.fuel * 100)), ("Fuel is fine, %d%%"):format(math.floor(c.fuel * 100)) },
cause = { "สคริปต์เติมเมื่อต่ำกว่า 60% ตอนกลับมาขาย หรือต่ำกว่า 25% จะกลับไปเติมทันที", "Refuels below 60% on sell trips, or at once below 25%" },
how = { "ไม่ต้องทำอะไร", "Nothing to do" } } end
end)
rule("boat_call", "walk sell fuel", function(c)
local n, s = c.st("เรียกเรือไม่มา", 240)
local off = c.st("พาหนะอยู่ไกล", 240)
if n + off < 2 then return nil end
local state = tostring(attr("BoatCallState") or s or "")
local f = { sev = 3, title = { "เรียกเรือไม่มา", "The boat doesn't come" }, fixes = { rescueFix() },
cause = { "เกมตอบว่า " .. (state ~= "" and state or "ไม่ทราบ"), "The game says " .. (state ~= "" and state or "unknown") },
how = { "รอสักครู่แล้วกดกู้ตัวละคร · ถ้าซ้ำหลายรอบ ส่งรายงานให้ผู้พัฒนา", "Wait, then try Unstick. If it repeats, send the report" } }
if state:find("TOW_OFFER", 1, true) or off > 0 then
f.cause = { "เรือจอดอยู่ไกล ต้องจ้างลุงเรือลาก", "The boat is far away and needs the tow" }
f.how = { "แท็บตกปลา → เปิด \"เรียกลุงเรือลากเมื่อพาหนะอยู่ไกล\"", "Fishing tab → turn on \"Pay Tow When Vehicle Is Far\"" }
if not Cfg.SeaTow then f.fixes = { setFix("เปิดเรียกเรือลาก", "Turn on tow", { SeaTow = true }) } end
elseif state:find("TOW", 1, true) then
f.sev = 1; f.cause = { "ลุงเรือลากกำลังพาเรือมา ใช้เวลาราวครึ่งนาที", "The tow is on its way, about half a minute" }; f.how = { "รอได้เลย", "Just wait" }; f.fixes = nil
elseif state:find("SUNK", 1, true) then
f.sev = 1; f.cause = { "เรือจม เกมให้รอก่อนเรียกลำใหม่", "The boat sank, the game makes you wait" }; f.how = { "รอได้เลย", "Just wait" }; f.fixes = nil
elseif n >= 5 then f.dev = true end
return f
end)
rule("mount", "walk sell fuel", function(c)
local n = c.st("ขึ้นเรือไม่ได้", 240)
local e, v = c.ev("mount", 240)
if n < 2 and e < 6 then return nil end
local held = type(v) == "table" and v.held
return { sev = 3, dev = n >= 4,
title = { "ขึ้นเรือ/ขึ้นรถไม่ได้", "Can't get on the vehicle" },
cause = held and { "ตัวละครโดนล้ม/ใส่กุญแจมืออยู่ (" .. tostring(held) .. ")", "Your character is knocked down or cuffed (" .. tostring(held) .. ")" }
or (type(v) == "table" and v.carrying) and { "ถือของอยู่ในมือ (" .. tostring(v.carrying) .. ") เกมไม่ให้นั่งคนขับ", "Holding something (" .. tostring(v.carrying) .. "), the game blocks driving" }
or (type(v) == "table" and v.used) and { "มีคนอื่นนั่งคนขับอยู่", "Someone else is in the driver seat" }
or { "เดินไปไม่ถึงที่นั่ง หรือเกมปฏิเสธ", "Couldn't reach the seat or the game refused" },
how = { "วางของในมือก่อน แล้วกดกู้ตัวละคร", "Drop what you hold, then tap Unstick" }, fixes = { rescueFix() } }
end)
rule("dock", "walk sell fuel", function(c)
local a, s = c.st("จอดท่าไม่สำเร็จ", 300)
local b = c.ev("stuck", 150, function(v) return type(v) == "table" and v.boat == true end)
if a < 2 and b < 4 then return nil end
return { sev = 3, dev = a >= 4 or b >= 8,
title = { "เรือติด ขับวนอยู่ที่เดิม", "The boat is stuck or circling" },
cause = { "มีเรือลำอื่นหรือแพขวางทาง หรือท่าเต็ม", "Another boat or raft is in the way, or the pier is busy" },
how = { "กดกู้ตัวละคร · ยังวนอยู่ให้ย้ายเซิร์ฟ", "Tap Unstick. Still circling? Hop server" },
fixes = { rescueFix(), { th = "ย้ายเซิร์ฟ", en = "Hop server", fn = function() Cfg._serverHop("manual") end } } }
end)
rule("walk_mode", "walk sell", function(c)
local n = c.st("เดินไปไม่ถึง", 240) + c.st("เดินไปไม่ได้", 240)
if n >= 2 and (Cfg.MoveMode == 4 or Cfg.MoveMode == 2) then return { sev = 3,
title = { "เดินไปไม่ถึงจุดหมาย", "Can't walk to the target" },
cause = { ("เดินไม่ถึง %d ครั้ง ทางมีน้ำหรือสิ่งกีดขวาง วิธี \"%s\" อ้อมไม่ได้"):format(n, Cfg.MoveMode == 4 and "เดินปกติ" or "วิ่งเร็ว"), ("Failed %d times, water or obstacles in the way"):format(n) },
how = { "แท็บ ⚙ ตั้งค่า → วิธีเดินทาง → \"บินนุ่ม\"", "Settings → Movement Mode → \"Smooth fly\"" },
fixes = { setFix("เปลี่ยนเป็นบินนุ่ม", "Use Smooth fly", { MoveMode = 3 }) } } end
end)
rule("walk_water", "walk", function(c)
if c.st("เดินปกติไปกลางน้ำไม่ได้", 120) > 0 then return { sev = 3,
title = { "วิธีเดินทางนี้ไปกลางน้ำไม่ได้", "This movement mode can't go over water" },
cause = { "ไซปูกับฉมวกอยู่กลางน้ำ แต่ตั้งวิธีเดินทางเป็น \"เดินปกติ\"", "Crab traps and spearfishing are on water but Movement is \"Normal walk\"" },
how = { "แท็บ ⚙ ตั้งค่า → วิธีเดินทาง → \"บินนุ่ม\"", "Settings → Movement Mode → \"Smooth fly\"" },
fixes = { setFix("เปลี่ยนเป็นบินนุ่ม", "Use Smooth fly", { MoveMode = 3 }) } } end
end)
rule("pulled", "walk", function(c)
local n = c.st("โดนดึงกลับ", 150) + c.st("ถูกเกมดึงกลับ", 150)
if n < 4 then return nil end
local fast = (Cfg.MoveMode == 3 and Cfg.TravelSpeed > 70) or (Cfg.MoveMode == 1 and Cfg.HopDist > 25) or (Cfg.BikeSpeed or 58) > 60
return { sev = 3, dev = not fast and n >= 8,
title = { "เกมดึงตัวกลับบ่อย", "The game keeps pulling you back" },
cause = { ("โดนดึงกลับ %d ครั้งใน 2 นาทีครึ่ง%s"):format(n, fast and " เพราะตั้งความเร็วสูงเกินไป" or " เน็ตหรือเซิร์ฟอาจหน่วง"), ("Pulled back %d times in 2.5 min%s"):format(n, fast and ", speed is set too high" or ", maybe lag") },
how = { "ลดความเร็วกลับค่าแนะนำ (บินนุ่ม 70 · วาร์ป 25 · รถ 58) หรือย้ายเซิร์ฟ", "Use the recommended speeds (fly 70, hop 25, bike 58) or hop server" },
fixes = { setFix("ตั้งความเร็วแนะนำ", "Use safe speeds", { TravelSpeed = 70, HopDist = 25, HopDelay = 0.35, BikeSpeed = 58 }) } }
end)
rule("frozen", "walk sell fuel fish durian", function(c)
if not c.mode or c.idle < 50 or c.still < 50 or c.now - (AI.modeAt or 0) < 50 then return nil end
local l = c.last
if l:find("ติดคุก", 1, true) or (l:find("รอ", 1, true) and not l:find("ล็อกการเดิน", 1, true)) then return nil end
return { sev = 3, dev = c.idle > 180,
title = { ("ตัวละครนิ่งมา %d วินาที"):format(math.floor(c.idle)), ("No activity for %d seconds"):format(math.floor(c.idle)) },
cause = { "ค้างอยู่ที่ขั้น: " .. (l ~= "" and l or "-"), "Stuck at: " .. (l ~= "" and l or "-") },
how = { "กดกู้ตัวละคร ถ้ายังค้างที่เดิมส่งรายงานให้ผู้พัฒนา", "Tap Unstick. If it freezes again, send the report" }, fixes = { rescueFix() } }
end)
rule("dead", "walk sell fuel fish durian", function(c)
local n, v = c.ev("died", 300, function(x) return type(x) == "table" and not tostring(x.st):find("รีเซ็ต", 1, true) end)
if n < 2 then return nil end
return { sev = 3, dev = true, title = { ("ตัวละครตาย %d ครั้งใน 5 นาที"):format(n), ("Died %d times in 5 minutes"):format(n) },
cause = { "ตายตอน: " .. tostring(v.st) .. " (" .. tostring(v.state) .. ")", "Died during: " .. tostring(v.st) .. " (" .. tostring(v.state) .. ")" },
how = { "ถ้ามีคนตีหรือยิง ให้ย้ายเซิร์ฟ · ถ้าไม่มีใครอยู่ใกล้ ส่งรายงานให้ผู้พัฒนา", "If players attack you, hop server. Otherwise send the report" },
fixes = { { th = "ย้ายเซิร์ฟ", en = "Hop server", fn = function() Cfg._serverHop("manual") end } } }
end)
rule("side", "other", function(c)
if (c.mode == "AutoSea" or c.mode == "AutoDurian") and (Cfg.AutoGarden or Cfg.AutoCageFeed) then return { sev = 1,
title = { "สวนผัก/กระชังพักไว้ชั่วคราว", "Garden and cage tasks are paused" },
cause = { "ระหว่างออกเรือหรือขี่รถ งานที่ต้องเดินจะไม่ทำ", "Walking tasks pause during Sea Farm and Durian Run" },
how = { "อยากให้ทำ ต้องปิดโหมดเรือ/รถก่อน", "Turn off the boat/bike mode to run them" } } end
end)
rule("rod", "fish", function(c)
if (not c.mode or c.mode == "AutoFish" or c.mode == "AutoSea") and #RodLib.list() == 0 then return { sev = 3,
title = { "ไม่มีเบ็ดในกระเป๋า", "No rod in your backpack" },
cause = { "ไม่มีเบ็ด เลยเหวี่ยงไม่ได้", "Nothing to cast with" },
how = { "ซื้อเบ็ดที่แม่ค้าปลา หรือหยิบจากชั้นเก็บเบ็ดใส่กระเป๋า", "Buy one at the fish market or take it from your rack" },
fixes = { { th = "ไปซื้อเบ็ด", en = "Buy a rod", fn = function() RodLib.buyTrip() end } } } end
end)
rule("cast", "fish", function(c)
local n, s = c.st("เหวี่ยงไม่", 150)
if n < 3 then return nil end
s = tostring(s)
local f = { sev = 3, title = { "เหวี่ยงเบ็ดไม่ได้ซ้ำ ๆ", "Casting keeps failing" }, cause = { s, s },
how = { "ขยับไปจุดอื่นแล้วลองใหม่ · ถ้าซ้ำส่งรายงานให้ผู้พัฒนา", "Move and try again. If it repeats, send the report" }, fixes = { rescueFix() }, dev = n >= 8 }
if s:find("NEED_BOAT", 1, true) or s:find("NEED_OWN", 1, true) then
f.cause = { "จุดที่เลือกต้องใช้เรือระดับสูงกว่านี้", "This spot needs a higher boat level" }
f.how = { "ตั้งจุดตกปลาเป็น \"อัตโนมัติ\" จะเลือกให้ตรงกับเรือ", "Set Fishing Spot to \"Auto\"" }
f.fixes = { setFix("ตั้งจุดเป็นอัตโนมัติ", "Use Auto spot", { SeaSpot = 1 }, function() VH.spot, VH.lvCap = nil, nil end) }; f.dev = nil
elseif s:find("น้ำ", 1, true) or s:find("NO_WATER", 1, true) then
f.cause = { "รอบตัวไม่มีน้ำให้เหวี่ยง", "No water around you" }
f.how = { "ไปยืนริมน้ำ หันหน้าเข้าหาน้ำ หรือใช้โหมดออกเรือ", "Stand at the edge facing water, or use Sea Farm" }; f.fixes = { seaFix() }; f.dev = nil
elseif s:find("INDOOR", 1, true) then
f.cause = { "ยืนในที่ร่ม เกมไม่ให้เหวี่ยง", "You are indoors" }; f.how = { "ออกไปยืนกลางแจ้ง", "Go outside" }; f.fixes = nil; f.dev = nil
elseif s:find("SWIM", 1, true) then
f.cause = { "กำลังว่ายน้ำอยู่", "You are swimming" }; f.how = { "ขึ้นจากน้ำก่อน", "Get out of the water" }; f.dev = nil
end
return f
end)
rule("lost", "fish", function()
if Stats.lost >= 8 and Stats.lost > Stats.caught * 0.5 then return { sev = 2,
title = { "ปลาหลุดบ่อย", "Losing many fish" },
cause = { ("หลุด %d ได้ %d มักเกิดจากเน็ตหน่วงหรือเบ็ดระดับต่ำ"):format(Stats.lost, Stats.caught), ("Lost %d, caught %d. Usually lag or a low-level rod"):format(Stats.lost, Stats.caught) },
how = { "ย้ายไปเซิร์ฟที่ ping ต่ำ หรือซื้อเบ็ดที่ดีขึ้น", "Hop to a lower-ping server or get a better rod" },
fixes = { setFix("ซื้อเบ็ดดีขึ้นอัตโนมัติ", "Auto buy better rod", { AutoBuyRod = true }) } } end
end)
rule("pole", "durian", function(c)
if c.mode == "AutoDurian" and not findTool(function(x) return x:GetAttribute("HarvestTool") == toolFor("Durian") end) then return { sev = 3,
title = { "ไม่มีไม้สอย (Pole)", "No harvesting pole" }, cause = { "สอยทุเรียนต้องมีไม้สอยในกระเป๋า", "You need a pole to cut durian" },
how = { "ซื้อไม้สอยที่ร้านเกษตรก่อน", "Buy one at the farm shop" } } end
end)
rule("bike", "durian walk", function(c)
local n, s = c.st("เรียกรถไม่มา", 240)
if n < 2 then return nil end
local state = tostring(attr("MotorbikeCallState") or "")
return { sev = state:find("CARGO", 1, true) and 1 or 3, dev = n >= 6, title = { "เรียกรถพ่วงไม่มา", "The sidecar doesn't come" },
cause = { state:find("CARGO", 1, true) and "รถคันเก่ายังมีของอยู่ เกมให้รอก่อนเรียกใหม่" or ("เกมตอบว่า " .. (state ~= "" and state or tostring(s))), "The game says " .. (state ~= "" and state or tostring(s)) },
how = { "รอสักครู่ ถ้าไม่มาให้กดกู้ตัวละคร · ต้องมีรถพ่วง ไม่ใช่มอเตอร์ไซค์เปล่า", "Wait, then Unstick. You need the sidecar, not a plain bike" }, fixes = { rescueFix() } }
end)
rule("durwait", "durian", function(c)
local n, s = c.st("รอคนสวน/ตำรวจเดินห่าง", 90)
if n > 0 and c.idle > 30 and (Cfg.DurAvoid > 100 or Cfg.CopAvoid > 110) then return { sev = 2,
title = { "ตั้งระยะหลบไกลเกินไป", "Avoid distance is too large" }, cause = { tostring(s), tostring(s) },
how = { "ลดระยะหลบในแท็บสวนผลไม้ (แนะนำ 85 / 90)", "Lower the avoid distances in the Orchard tab (85 / 90)" },
fixes = { setFix("ใช้ค่าแนะนำ", "Use recommended", { DurAvoid = 85, CopAvoid = 90 }) } } end
end)
rule("quota", "durian", function(c)
if c.mode == "AutoDurian" and tonumber(attr("OrchardQuotaLeft")) == 0 then return { sev = 1,
title = { "โควตาทุเรียนวันนี้หมดแล้ว", "Today's durian quota is used up" }, cause = { "ขายต่อได้แต่ราคาเหลือน้อยมาก", "You can still sell, at a much lower price" },
how = { "เปลี่ยนไปออกเรือจะคุ้มกว่า", "Sea Farm pays better now" }, fixes = { seaFix() } } end
end)
rule("stars", "durian walk", function()
if anum("WantedStars") > 0 then return { sev = 2,
title = { ("ติดดาว %d ดวง"):format(anum("WantedStars")), ("Wanted: %d star(s)"):format(anum("WantedStars")) },
cause = { "ตำรวจกำลังตาม สคริปต์จะหนีหรือรอดาวหายก่อน", "Police are after you, the script escapes or waits first" }, how = { "ปล่อยให้สคริปต์หนีเอง อย่ากดรีเซ็ตตัว (ตายตอนติดดาว = เข้าคุก)", "Let it escape. Don't reset, dying while wanted means jail" } } end
end)
rule("hopat", "hop", function()
if Cfg.AutoHopCrowd and (tonumber(Cfg.HopAt) or 6) <= 5 then return { sev = 2,
title = { ("ตั้งย้ายเซิร์ฟไว้ที่ %d คน ต่ำเกินไป"):format(Cfg.HopAt), ("Hop limit %d is too low"):format(Cfg.HopAt) },
cause = { "เซิร์ฟคนน้อยสุดในเกมมักมี 5-6 คนอยู่แล้ว เลยย้ายวนไม่ได้ฟาร์ม", "The emptiest servers already have 5-6 players, so it keeps hopping" },
how = { "แท็บตั้งค่า → \"ย้ายเมื่อคนในเซิร์ฟครบ\" แนะนำ 8", "Settings → set the hop count to about 8" }, fixes = { setFix("ตั้งเป็น 8", "Set to 8", { HopAt = 8 }) } } end
end)
rule("hopq", "hop", function()
if Cfg.HopReexec and not (has(queue_on_teleport) or (type(syn) == "table" and has(syn.queue_on_teleport)) or (type(fluxus) == "table" and has(fluxus.queue_on_teleport))) then return { sev = 1,
title = { "ตัวรันนี้รันต่อหลังย้ายเซิร์ฟไม่ได้", "This executor can't re-run after a hop" },
cause = { "ไม่มีคำสั่ง queue_on_teleport", "No queue_on_teleport support" }, how = { "ย้ายเซิร์ฟแล้วต้องกดรันสคริปต์เอง หรือเปลี่ยนตัวรัน", "Run the script again after each hop, or use another executor" } } end
end)
rule("hopoff", "hop", function()
if not Cfg.AutoHopCrowd then return { sev = 1, title = { "ย้ายเซิร์ฟอัตโนมัติปิดอยู่", "Auto hop is off" }, cause = { "ต้องเปิดก่อนถึงจะย้ายเมื่อคนเยอะ", "It must be on to hop when crowded" },
how = { "แท็บตั้งค่า → \"ย้ายเซิร์ฟอัตโนมัติเมื่อคนเยอะ\"", "Settings → \"Auto Hop When Crowded\"" }, fixes = { setFix("เปิดเลย (8 คน)", "Turn on (8)", { AutoHopCrowd = true, HopAt = 8 }) } } end
end)
AI.TOPICS = {
{ id = "sell", th = "ไม่ขายปลา", en = "Won't sell", keys = { "ขาย", "sell", "แม่ค้า", "ลัง" } },
{ id = "fuel", th = "ไม่เติมน้ำมัน", en = "Won't refuel", keys = { "น้ำมัน", "เติม", "fuel", "ปั๊ม" } },
{ id = "walk", th = "เดิน/ขับติด", en = "Stuck", keys = { "ติด", "เดิน", "ขับ", "วน", "ค้าง", "นิ่ง", "ดึงกลับ", "กระโดด", "stuck", "freeze" } },
{ id = "fish", th = "ตกปลาไม่ได้", en = "Won't fish", keys = { "ตกปลา", "เบ็ด", "เหวี่ยง", "หลุด", "fish", "rod", "cast" } },
{ id = "durian", th = "ทุเรียน", en = "Durian", keys = { "ทุเรียน", "สวน", "ขโมย", "รถ", "ตำรวจ", "durian", "bike" } },
{ id = "hop", th = "ย้ายเซิร์ฟ", en = "Server hop", keys = { "เซิ", "ย้าย", "server", "hop" } },
}
AI.scan = function(topic)
local c, out = context(), {}
for _, r in ipairs(R_) do
if not topic or (" " .. r.topics .. " "):find(" " .. topic .. " ", 1, true) then
local ok, f = pcall(r.fn, c)
if ok and f and (topic or f.sev >= 2) and not (not topic and r.id == "nomode" and AI.quiet) then f.id = r.id; table.insert(out, f) end
if not ok then dbg("ai rule", r.id .. ": " .. tostring(f)) end
end
end
table.sort(out, function(a, b) return a.sev > b.sev end)
return out, c
end
AI.topicOf = function(text)
text = text:lower()
local best, bn
for _, t in ipairs(AI.TOPICS) do
local n = 0
for _, k in ipairs(t.keys) do if text:find(k, 1, true) then n += 1 end end
if n > 0 and (not bn or n > bn) then best, bn = t.id, n end
end
return best
end
AI.isHowto = function(text)
text = text:lower()
for _, k in ipairs({ "เปิดอะไร", "เปิดไร", "เปิดตัวไหน", "เปิดฟัง", "ต้องเปิด", "ควรเปิด", "which switch", "what should i turn", "what to turn on" }) do
if text:find(k, 1, true) then return true end
end
return false
end
AI.howto = function(topic)
local function row(on, th, en) return (on and "✅ " or "⬜ ") .. (Cfg.Lang == "en" and en or th) end
if topic == "durian" then
return { row(Cfg.AutoDurian, "ขโมยทุเรียนด้วยรถพ่วง (แท็บสวนผลไม้)", "Durian Run (Orchard tab)"), row(Cfg.SeaRefuel, "เติมน้ำมันอัตโนมัติ (แท็บตกปลา)", "Auto Refuel (Fishing tab)"),
row(Cfg.SeaTow, "เรียกลุงเรือลาก (แท็บตกปลา)", "Pay Tow (Fishing tab)") }
elseif topic == "hop" then
return { row(Cfg.AutoHopCrowd, "ย้ายเซิร์ฟอัตโนมัติเมื่อคนเยอะ (แท็บตั้งค่า)", "Auto Hop When Crowded (Settings)"),
row((tonumber(Cfg.HopAt) or 0) >= 7, "ย้ายเมื่อคนครบ แนะนำ 8 ตอนนี้ " .. tostring(Cfg.HopAt), "Hop count, about 8. Now " .. tostring(Cfg.HopAt)),
row(Cfg.HopReexec, "รันต่ออัตโนมัติเมื่อเข้าเซิร์ฟใหม่", "Resume in new server"), row(Cfg.AutoRejoin, "กลับเข้าเกมเองเมื่อหลุด / โดนเตะ", "Auto rejoin") }
end
return { row(Cfg.AutoSea, "โหมดออกเรือ · ขายปลาให้เองเมื่อเต็ม", "Sea Farm · sells by itself when full"), row(Cfg.SeaRefuel, "เติมน้ำมันอัตโนมัติ", "Auto Refuel"),
row(Cfg.SeaTow, "เรียกลุงเรือลากเมื่อเรืออยู่ไกล", "Pay Tow When Vehicle Is Far"), row(Cfg.SeaReset, "รีเซ็ตกลับแพเมื่อเรืออยู่ไกล", "Reset To Raft"),
row(Cfg.AutoBucket, "ใส่ปลาลงถังอัตโนมัติ", "Auto Bucket"), row((tonumber(Cfg.FishMinPrice) or 0) == 0, "ราคาปลาขั้นต่ำ = 0 (เก็บทุกตัว)", "Minimum fish price = 0 (keep all)") }, seaFix()
end
AI.seaFix = seaFix
AI.report = function()
local c = context()
local l = { "shawtyX " .. AI.VER .. " | " .. os.date("%Y-%m-%d %H:%M"),
"exec=" .. tostring(identifyexecutor and (identifyexecutor()) or "?") .. " touch=" .. tostring(UserInputService.TouchEnabled)
.. " fpp=" .. tostring(has(fireproximityprompt)) .. " queue=" .. tostring(has(queue_on_teleport)) .. " file=" .. tostring(has(writefile)),
("mode=%s money=%d raft=%s boatLv=%s fuel=%s crate=%d/%d bucket=%d/%d carry=%s call=%s"):format(tostring(c.mode), c.money, tostring(attr("RaftLevel")), tostring(attr("BoatLevel")),
c.fuel and math.floor(c.fuel * 100) .. "%" or "-", c.crate, c.cap, c.bn, c.bc, tostring(attr("Carrying")), tostring(attr("BoatCallState"))) }
local r = hrp()
if r then table.insert(l, ("pos=%d,%d,%d idle=%ds"):format(r.Position.X, r.Position.Y, r.Position.Z, c.idle)) end
local s = {}
for _, k in ipairs({ "MoveMode", "TravelSpeed", "SeaRefuel", "SeaTow", "SeaReset", "SeaSpot", "AutoSell", "AutoBucket", "FishMinPrice", "GhostWalk", "BikeGhost", "BikeSpeed", "DurAvoid", "CopAvoid", "AutoHopCrowd", "HopAt" }) do
table.insert(s, k .. "=" .. tostring(Cfg[k]))
end
table.insert(l, table.concat(s, " "))
for _, f in ipairs((AI.scan(nil))) do table.insert(l, "! " .. f.id .. ": " .. f.cause[1]) end
table.insert(l, "-- events")
for i = math.max(1, #AI.ev - 11), #AI.ev do
local x = AI.ev[i]
local ok, j = pcall(function() return type(x.v) == "table" and game:GetService("HttpService"):JSONEncode(x.v) or tostring(x.v) end)
table.insert(l, ("-%ds %s %s"):format(c.now - x.t, x.tag, ok and j:sub(1, 150) or "?"))
end
table.insert(l, "-- status")
for i = math.max(1, #AI.st - 14), #AI.st do table.insert(l, ("-%ds %s"):format(c.now - AI.st[i].t, AI.st[i].s:sub(1, 90))) end
return table.concat(l, "\n")
end
local function watchBody(ch)
local h = ch and ch:WaitForChild("Humanoid", 10)
if not h then return end
local hp, hits = h.Health, {}
local function snap(extra)
local r = ch:FindFirstChild("HumanoidRootPart")
local o = { st = statusText:sub(1, 60), state = h:GetState().Name, floor = h.FloorMaterial.Name, seat = h.SeatPart ~= nil, hp = math.floor(h.Health), max = math.floor(h.MaxHealth) }
if r then o.pos = ("%d,%d,%d"):format(r.Position.X, r.Position.Y, r.Position.Z); o.vy = math.floor(r.AssemblyLinearVelocity.Y) end
for k, v in pairs(extra or {}) do o[k] = v end
return o
end
track(h.HealthChanged:Connect(function(v)
if v < hp - 4 then
table.insert(hits, ("%.1f:%d"):format(os.clock() % 1000, math.floor(hp - v)))
if #hits > 8 then table.remove(hits, 1) end
if v > 0 then dbg("hurt", snap({ from = math.floor(hp) })) end
end
hp = v
end))
track(h.Died:Connect(function() dbg("died", snap({ hits = table.concat(hits, " ") })) end))
end
if char() then task.spawn(watchBody, char()) end
track(LP.CharacterAdded:Connect(watchBody))
table.insert(Threads, task.spawn(function()
while Alive do
task.wait(1)
local r = hrp()
if r then
if not AI.pos or (r.Position - AI.pos).Magnitude > 4 then AI.pos, AI.movedAt = r.Position, os.clock() end
end
AI.tick = (AI.tick or 0) + 1
if Cfg.AIWatch and AI.alert and AI.tick % 5 == 0 and os.clock() - AI.born > 20 then
AI.quiet = true
local ok, l, c = pcall(AI.scan, nil)
if ok and not c.mode then l = {} end
AI.quiet = false
for _, f in ipairs(ok and l or {}) do
if f.sev >= 3 and not (AI.seen[f.id] and os.clock() - AI.seen[f.id] < 300) then
AI.seen[f.id] = os.clock()
dbg("ai", { id = f.id, cause = f.cause[1] })
pcall(AI.alert, f)
break
end
end
end
end
end))
end
Cfg._initAI()
Cfg.AutoRejoin = true
Cfg._initRejoin = function()
local RJ = { file = "shawtyX_active.json", log = "shawtyX_rejoin.json" }
Cfg._RJ = RJ
local Http = game:GetService("HttpService")
local function readJson(f)
local ok, d = pcall(function() return isfile(f) and Http:JSONDecode(readfile(f)) or nil end)
return ok and type(d) == "table" and d or nil
end
local function writeJson(f, d)
if not writefile then return end
local ok, err = pcall(function() writefile(f, Http:JSONEncode(d)) end)
if not ok and not RJ.warned then RJ.warned = true; dbg("rejoin save", "ERROR " .. tostring(err)) end
end
local function mode()
for _, k in ipairs(MAIN_MODES) do if Cfg[k] then return k end end
return nil
end
RJ.old = readJson(RJ.file)
RJ.apply = function()
local d = RJ.old
RJ.old = nil
RJ.ready = true
if not (Cfg.HopReexec and d and d.re ~= false and table.find(MAIN_MODES, d.mode) and os.time() - (tonumber(d.t) or 0) < 1200) then return end
if d.job == game.JobId or mode() then return end
Cfg[d.mode] = true
Cfg._hopQuiet = math.max(Cfg._hopQuiet or 0, os.clock() + 45)
paintToggles()
setStatus("เข้าเซิร์ฟใหม่แล้ว ทำโหมดเดิมต่อ")
Cfg._hopLog("resume", { mode = d.mode, away = os.time() - (tonumber(d.t) or 0), why = d.why })
end
local function save(why)
if RJ.ready then writeJson(RJ.file, { mode = mode(), t = os.time(), re = Cfg.HopReexec == true, job = game.JobId, why = why }) end
end
RJ.stop = function() RJ.ready = false; writeJson(RJ.file, { t = os.time(), re = false, job = game.JobId }) end
RJ.queue = function()
if genv.NS_QueuedJob == game.JobId then return true end
local q = queue_on_teleport or (type(syn) == "table" and syn.queue_on_teleport) or (type(fluxus) == "table" and fluxus.queue_on_teleport)
if type(q) ~= "function" then return false end
local code = "repeat task.wait() until game:IsLoaded() if game.PlaceId~=" .. game.PlaceId .. " then return end task.wait(2) "
.. "local g=(getgenv and getgenv()) or _G if g.NS_AF_Stop then return end "
.. "local ok,d=pcall(function() return isfile('" .. RJ.file .. "') and game:GetService('HttpService'):JSONDecode(readfile('" .. RJ.file .. "')) end) "
.. "if ok and type(d)=='table' and d.re==false then return end "
.. "local ok2,src=pcall(function() if isfile and readfile and isfile('AutoFarm_shawtyX.lua') then return readfile('AutoFarm_shawtyX.lua') end return game:HttpGet('" .. Cfg._GIST .. "') end) "
.. "if ok2 and src then local f=loadstring(src) if f then f() end end"
genv.NS_QueuedJob = game.JobId
task.spawn(function()
local ok, err = pcall(q, code)
RJ.queued = ok
if not ok then genv.NS_QueuedJob = nil; dbg("rejoin queue", "ERROR " .. tostring(err)) end
end)
return true
end
local going = false
local function rejoin(code, msg)
if going or not Alive or not Cfg.AutoRejoin then return end
local m = mode()
local text = tostring(msg):lower()
Cfg._hopQuiet = math.huge
local now = os.time()
local info = { code = code, msg = tostring(msg):sub(1, 160), mode = m }
if not m then info.skip = "no mode"; Cfg._hopLog("lost", info); return end
if code == 264 or code == 273 or text:find("banned", 1, true) or text:find("แบน", 1, true) then info.skip = "other device / ban"; Cfg._hopLog("lost", info); return end
going = true
local h, kicks, all = readJson(RJ.log) or {}, 0, 0
local keep = {}
for _, x in ipairs(h) do
if type(x) == "table" and now - (tonumber(x.t) or 0) < 3600 then
table.insert(keep, x)
if x.kick then kicks += 1 end
if now - x.t < 1800 then all += 1 end
end
end
local kick = code == 267
if (kick and kicks >= 2) or all >= 6 then
info.skip = kick and "kicked 3 times in 1 h" or "lost 7 times in 30 min"
Cfg._hopLog("lost", info)
setStatus("หลุด/โดนเตะบ่อยเกินไป หยุดกลับเข้าเกมเอง พักก่อนแล้วค่อยเล่นใหม่")
return
end
table.insert(keep, { t = now, kick = kick or nil })
writeJson(RJ.log, keep)
save(kick and "kick" or "lost")
info.queued = RJ.queue()
Cfg._hopLog("lost", info)
local wait_ = kick and 20 or 6
for i = wait_, 1, -1 do
if not (Alive and Cfg.AutoRejoin) then going = false; return end
setStatus(("หลุดจากเซิร์ฟ กลับเข้าเกมใน %d วิ"):format(i))
task.wait(1)
end
for try = 1, 4 do
if not Alive then return end
save(kick and "kick" or "lost")
local ok, err = pcall(function() game:GetService("TeleportService"):Teleport(game.PlaceId, LP) end)
Cfg._hopLog("rejoin", { try = try, ok = ok, err = not ok and tostring(err):sub(1, 120) or nil })
task.wait(25)
end
going = false
end
RJ.rejoin = rejoin
local trace = {}
table.insert(Threads, task.spawn(function()
local last
while Alive do
local r, h = hrp(), hum()
if r and h then
local p = r.Position
table.insert(trace, ("%s %.0f,%.0f,%.0f d=%.1f %s%s%s%s%s"):format(os.date("%H:%M:%S"), p.X, p.Y, p.Z, last and (p - last).Magnitude or 0, h:GetState().Name,
h.SeatPart and " seat" or "", traveling and " fly" or "", hoverPos and " hover" or "", h.Health <= 0 and " dead" or ""))
if #trace > 240 then table.remove(trace, 1) end
last = p
end
task.wait(0.5)
end
end))
local dumped = 0
RJ.dump = function(code, msg)
if not (writefile and readfile and isfile) or os.clock() - dumped < 20 then return end
dumped = os.clock()
pcall(function()
local old = isfile("shawtyX_kick.txt") and readfile("shawtyX_kick.txt") or ""
local log = isfile("shawtyX_log.txt") and readfile("shawtyX_log.txt") or ""
writefile("shawtyX_kick.txt", (old .. "\n######## " .. os.date("%Y-%m-%d %H:%M:%S") .. " code=" .. tostring(code) .. " mode=" .. tostring(mode()) .. "\n" .. tostring(msg)
.. "\n-- position\n" .. table.concat(trace, "\n") .. "\n-- log\n" .. log:sub(-20000)):sub(-150000))
end)
end
local Gui = game:GetService("GuiService")
local function onError(msg)
if not msg or msg == "" then return end
local code = -1
pcall(function() code = Gui:GetErrorCode().Value end)
if code == 285 then return end
if code >= 256 and code < 512 then RJ.dump(code, msg); task.spawn(rejoin, code, msg) end
end
pcall(function() track(Gui.ErrorMessageChanged:Connect(onError)) end)
table.insert(Threads, task.spawn(function()
local last
while Alive do
local m = tostring(mode()) .. tostring(Cfg.HopReexec)
if RJ.ready and (m ~= last or os.clock() - (RJ.at or 0) > 10) then last, RJ.at = m, os.clock(); save() end
task.wait(1)
end
end))
table.insert(Threads, task.spawn(function()
while Alive do
if Cfg.HopReexec and RJ.ready then RJ.queue() end
task.wait(5)
end
end))
end
Cfg._initRejoin()
Cfg._initKB = function()
local AI, VH = Cfg._AI, Cfg._VH
local KB = { ctl = {} }
AI.KB = KB
local function en() return Cfg.Lang == "en" end
local function W(th, e) return en() and e or th end
local function low(fn, ...)
local s_ = type(syn) == "table" and syn or {}
local set = setthreadidentity or setidentity or setthreadcontext or s_.set_thread_identity
if type(set) ~= "function" then return pcall(fn, ...) end
local r
task.spawn(function(...)
pcall(set, 2)
r = table.pack(pcall(fn, ...))
end, ...)
local t = os.clock()
while not r and os.clock() - t < 5 do task.wait() end
if not r then return false, "timeout" end
return table.unpack(r, 1, r.n)
end
local mods = {}
local function mod(name, shared)
if mods[name] == nil then
local inst = (shared and Shared or Config):FindFirstChild(name)
mods[name] = inst and safeRequire(inst) or false
end
return mods[name] or nil
end
local function tr(key, vars)
local t = mod("Text", true)
if not (t and type(key) == "string") then return tostring(key) end
local ok, s = pcall(function() return ((vars and t.format or t.translate)(key, vars, en() and "en" or "th")) end)
s = ok and type(s) == "string" and s or key
return (s:gsub("<[^>]->", ""):gsub("{%w+}", "…"):gsub("%*%*", ""):gsub("!!", ""):gsub("\\n", "\n    "):gsub("\n%s*…%s*", "\n    "))
end
KB.tr = tr
local function baht(n)
local s = tostring(math.floor((tonumber(n) or 0) + 0.5)):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
return "฿" .. s
end
local function has(text, list)
for _, k in ipairs(list) do if text:find(k, 1, true) then return k end end
return nil
end
local function night()
local t = game:GetService("Lighting").ClockTime
return t >= 18.5 or t < 5.5
end
local function boatLv() return tonumber(LP:GetAttribute("BoatLevel")) or 1 end
local function raftLv() return tonumber(LP:GetAttribute("RaftLevel")) or 1 end
local function rodLv()
local p = RodLib.pick()
return math.clamp(tonumber(p and p.tier) or 1, 1, 5)
end
local function B(th, e, fn) return { th = th, en = e, fn = fn } end
KB.zones = function(rod, isNight)
local Z, O, F, R, M = mod("Zones"), mod("FishOdds", true), mod("Fish"), mod("Rods"), mod("Mutations")
if not (Z and O and F and R) then return nil end
local function rough(id, z)
local zid, tot, w, list = z.fallbackZone or id, 0, {}, {}
local rc = R.Levels[rod].rarityChances
for i in ipairs(F.RarityOrder) do w[i] = (rc[i] or 0) * ((z.rarityMult or {})[i] or 1); tot += w[i] end
for i, rn in ipairs(F.RarityOrder) do
local g = {}
for sid, sp in pairs(F.Species) do
if sp.rarity == rn and not sp.bridgeOnly and (sp.time ~= "Night" or isNight) and table.find(sp.zones, zid) then table.insert(g, sid) end
end
for _, sid in ipairs(g) do table.insert(list, { sid, w[i] / math.max(tot, 1e-6) / #g }) end
end
return list
end
local out = {}
for id, z in pairs(Z) do
if type(z) == "table" and z.nameKey and id ~= "Illegal" then
local ok, r = low(function()
local okC, ch = pcall(O.chances, id, rod, isNight)
local okB, lo, hi = pcall(O.bite, id, rod)
if not okB then lo, hi = R.Levels[rod].bite.min * (z.biteMult or 1), R.Levels[rod].bite.max * (z.biteMult or 1) end
local okA, avg = false, nil
if okC then okA, avg = pcall(O.avgPrice, ch, id) else KB.zoneErr = id .. ": " .. tostring(ch); KB.rough = true; ch = rough(id, z) end
if not okA then
avg = 0
for _, x in ipairs(ch) do avg += x[2] * O.price(x[1], id) end
avg *= 1 + ((M and M.Types.Gold.chance or 3) + 3 * (M and M.Types.Rainbow.chance or 0.5)) / 100
end
local best = {}
for _, x in ipairs(ch) do
if x[2] >= 0.004 then table.insert(best, { id = x[1], p = O.price(x[1], id), c = x[2] }) end
end
table.sort(best, function(a, b) return a.p > b.p end)
return { id = id, name = tr(z.nameKey), need = tonumber(z.needsBoatLevel) or 0, avg = avg, perMin = avg * 60 / ((lo + hi) / 2 + 5), best = best }
end)
if ok then table.insert(out, r) else KB.zoneErr = id .. ": " .. tostring(r) end
end
end
table.sort(out, function(a, b) return a.perMin > b.perMin end)
if KB.zoneErr then dbg("ai kb", "zones " .. KB.zoneErr); KB.zoneErr = nil end
return #out > 0 and out or nil
end
local function fishName(id)
local F = mod("Fish")
local s = F and F.Species[id]
return s and tr(s.nameKey) or id
end
KB.price = function()
local rod, boat = rodLv(), boatLv()
local zs = KB.zones(rod, night())
if not zs then return nil end
local l, can, best = {}, {}, nil
for _, z in ipairs(zs) do if z.need <= boat then table.insert(can, z) end end
best = can[1]
if not best then return nil end
local M = mod("Mutations")
local g, r = M and M.Types.Gold.multiplier or 2, M and M.Types.Rainbow.multiplier or 4
table.insert(l, W("<b>ราคาปลา = ราคาต่อกิโล × น้ำหนัก</b>  ปลาทอง ×" .. g .. " ปลารุ้ง ×" .. r, "<b>Price = price per kg × weight</b>  Gold ×" .. g .. " Rainbow ×" .. r))
table.insert(l, W(("\n<b>1. จุดที่คุ้มสุดตอนนี้</b> (เรือ Lv%d เบ็ด Lv%d)"):format(boat, rod), ("\n<b>1. Best spots now</b> (boat Lv%d, rod Lv%d)"):format(boat, rod)))
for i = 1, math.min(3, #can) do
table.insert(l, ("%s %s  %s %s/%s · ≈%s/%s"):format(i == 1 and "⭐" or "•", can[i].name, W("เฉลี่ย", "avg"), baht(can[i].avg), W("ตัว", "fish"), baht(can[i].perMin), W("นาที", "min")))
end
local n = {}
for i = 1, math.min(4, #best.best) do table.insert(n, ("%s (%s)"):format(fishName(best.best[i].id), baht(best.best[i].p))) end
table.insert(l, W("\n<b>2. ปลาแพงที่ " .. best.name .. ":</b> ", "\n<b>2. Pricey fish at " .. best.name .. ":</b> ") .. table.concat(n, ", "))
local E, step = mod("Economy"), 3
local rp = E and E.Shop and E.Shop.Rods and E.Shop.Rods[rod + 1]
if rp then
local z2 = KB.zones(rod + 1, night())
for _, z in ipairs(z2 or {}) do
if z.id == best.id then
table.insert(l, W(("\n<b>%d. อัปเบ็ดเป็น Lv%d</b> (%s): เฉลี่ย %s → %s ต่อตัว และปลากินเร็วขึ้น"):format(step, rod + 1, baht(rp), baht(best.avg), baht(z.avg)),
("\n<b>%d. Rod Lv%d</b> (%s): %s → %s per fish, faster bites"):format(step, rod + 1, baht(rp), baht(best.avg), baht(z.avg))))
step += 1
end
end
end
local bp = boat < 3 and E and E.Shop and E.Shop.Boats and E.Shop.Boats[boat + 1]
if bp then
for _, z in ipairs(zs) do
if z.need == boat + 1 then
table.insert(l, W(("<b>%d. เรือ Lv%d</b> (%s) เปิดจุด %s เฉลี่ย %s/ตัว"):format(step, boat + 1, baht(bp), z.name, baht(z.avg)), ("<b>%d. Boat Lv%d</b> (%s) unlocks %s, avg %s/fish"):format(step, boat + 1, baht(bp), z.name, baht(z.avg))))
step += 1
break
end
end
end
local R = mod("RaftLevels")
local lv = R and R.get(raftLv())
if lv then table.insert(l, W(("<b>%d. ขุนในกระชังก่อนขาย</b> แพ Lv%d ขุนจนอ้วนเต็มที่ขายได้ ×%s"):format(step, raftLv(), tostring(lv.peak)), ("<b>%d. Fatten in a cage first</b>: raft Lv%d sells at ×%s when full"):format(step, raftLv(), tostring(lv.peak)))) end
local b = VH.myBoat()
local now = b and VH.spotFor(b) or ({ "RockIsland", "DeepSea", "FarDeep" })[math.clamp(boat, 1, 3)]
local btn = AI.seaFix()
if best.id ~= now then
local Z = mod("Zones")
local an = Z and Z[now] and tr(Z[now].nameKey) or now
local idx
for i, x in ipairs(VH.SPOTS) do if x.id == best.id then idx = i end end
table.insert(l, W("\nℹ ตอนนี้โหมดออกเรือตั้งไปที่ " .. an, "\nℹ Sea Farm is set to " .. an) .. (idx and "" or W(" · จุดนี้ต้องขับไปเอง", ", drive there yourself")))
if idx then btn = B("ออกเรือไปตกที่" .. best.name, "Sail and fish at " .. best.name, function() AI.seaFix().fn(); Cfg.SeaSpot = idx; VH.spot = nil; paintToggles() end) end
end
table.insert(l, W("\n<i>เป็นค่าประมาณจากสูตรในเกม ไม่รวมบูสต์และโบนัสจุติ</i>", "\n<i>Estimates from the game's formula, without boosts or rebirth bonus</i>"))
return { text = table.concat(l, "\n"), buttons = { btn } }
end
KB.species = function(text)
local F, Z = mod("Fish"), mod("Zones")
if not F then return nil end
local hit, hl
for id, s in pairs(F.Species) do
local name = tr(s.nameKey):lower()
for _, v in ipairs({ name, (name:gsub("^ปลา", "")) }) do
if #v >= (en() and 4 or 9) and text:find(v, 1, true) and (not hl or #v > hl) then hit, hl = id, #v end
end
end
if not hit then return nil end
local s, O = F.Species[hit], mod("FishOdds", true)
local near, base = {}, tr(F.Species[hit].nameKey)
for id, x in pairs(F.Species) do
local nm = tr(x.nameKey)
if id ~= hit and nm ~= base and nm:find(base, 1, true) then table.insert(near, nm) end
end
local E = mod("Economy")
local FM = mod("FishMath", true)
local zs = {}
for _, z in ipairs(s.zones or {}) do if Z and Z[z] then table.insert(zs, tr(Z[z].nameKey) .. ((Z[z].needsBoatLevel or 0) > 1 and (W(" (เรือ Lv", " (boat Lv") .. Z[z].needsBoatLevel .. ")") or "")) end end
local okA, avg = pcall(function() return O.price(hit) end)
local okM, top = pcall(function() return FM.catchPrice({ species = hit, mutation = "Normal", weightKg = s.weight.max }) end)
local RN = { Common = W("ธรรมดา", "Common"), Uncommon = W("ไม่ค่อยเจอ", "Uncommon"), Rare = W("หายาก", "Rare"), Epic = W("หายากมาก", "Epic"), Legendary = W("ตำนาน", "Legendary"), Illegal = W("⚠ ผิดกฎหมาย", "⚠ Illegal") }
local T_ = { Night = W("ตกได้เฉพาะกลางคืน", "Night only"), NightMore = W("กลางคืนเจอบ่อยขึ้น", "More at night") }
local l = { "<b>" .. tr(s.nameKey) .. "</b>  (" .. (RN[s.rarity] or s.rarity) .. ")" }
if okA and okM then table.insert(l, W("ราคา: เฉลี่ย ", "Price: avg ") .. baht(avg) .. W(" · ตัวใหญ่สุด ", " · biggest ") .. baht(top) .. W(" (ทอง ×2 รุ้ง ×4)", " (Gold ×2, Rainbow ×4)")) end
table.insert(l, W("น้ำหนัก: ", "Weight: ") .. s.weight.min .. "-" .. s.weight.max .. W(" กก.", " kg"))
if #zs > 0 then table.insert(l, W("หาได้ที่: ", "Found at: ") .. table.concat(zs, ", ")) end
if s.netOnly then table.insert(l, W("ได้จากเรือไดหมึก ตกด้วยเบ็ดไม่ได้", "Squid boat only, not by rod")) end
table.insert(l, T_[s.time] or W("เจอได้ทั้งวัน", "All day"))
if s.illegal then table.insert(l, W("ปลาผิดกฎหมาย แนะนำให้ปล่อย สคริปต์ปล่อยให้เองถ้าไม่เปิด \"เก็บปลาผิดกฎหมาย\"", "Illegal: release it. The script releases it unless Keep Illegal is on")) end
if #near > 0 then table.insert(l, W("ชนิดที่ชื่อใกล้กัน: ", "Similar: ") .. table.concat(near, ", ")) end
local _ = E
return { text = table.concat(l, "\n") }
end
KB.gear = function(what)
local E, R = mod("Economy"), mod("Rods")
local l, cash = {}, money()
if what ~= "boat" and R and E then
table.insert(l, W("<b>🎣 เบ็ด</b> (โอกาสปลาหายากขึ้นไป)", "<b>🎣 Rods</b> (chance of Rare or better)"))
for i, x in ipairs(R.Levels) do
local ok, c = pcall(R.chances, i)
c = ok and c or x.rarityChances
local p = E.Shop.Rods[i] or 0
table.insert(l, ("%s Lv%d %s  %s · %.0f%%"):format(i <= rodLv() and "✅" or (cash >= p and "🟢" or "⬜"), i, tr(x.nameKey), baht(p), c[3] + c[4] + c[5]))
end
end
if what ~= "rod" and E then
table.insert(l, W("<b>🚤 เรือ</b>", "<b>🚤 Boats</b>"))
local Z = mod("Zones") or {}
for i = 1, 3 do
local z = {}
for id, x in pairs(Z) do if id ~= "Illegal" and (x.needsBoatLevel or 0) == i then table.insert(z, tr(x.nameKey)) end end
local p = E.Shop.Boats[i] or 0
table.insert(l, ("%s Lv%d  %s · %s"):format(i <= boatLv() and "✅" or (cash >= p and "🟢" or "⬜"), i, baht(p), table.concat(z, ", ")))
end
end
if #l == 0 then return nil end
table.insert(l, W("\n✅ มีแล้ว · 🟢 เงินพอซื้อ (มี " .. baht(cash) .. ")", "\n✅ owned · 🟢 affordable (you have " .. baht(cash) .. ")"))
table.insert(l, W("ให้สคริปต์ซื้อเองได้: แท็บตกปลา → \"ซื้อเบ็ด...\" / \"ซื้อเรือ...\"", "The script can buy them: Fishing tab"))
return { text = table.concat(l, "\n"), buttons = what ~= "boat" and rodLv() < 5 and cash >= (E.Shop.Rods[rodLv() + 1] or math.huge) and { B("ไปซื้อเบ็ดที่ดีกว่า", "Buy a better rod", function() RodLib.buyTrip() end) } or nil }
end
KB.raft = function()
local R = mod("RaftLevels")
if not R then return nil end
local a, b = R.get(raftLv()), raftLv() < (R.MAX_LEVEL or 10) and R.get(raftLv() + 1) or nil
local l = { W(("<b>แพตอนนี้ Lv%d</b>: กระชัง %d · ไซ %d · ถัง %d · แปลงผัก %d · ขุนปลา ×%s"):format(a.level, a.cages, a.traps, a.bucket, a.gardenSpots, tostring(a.peak)),
("<b>Raft Lv%d</b>: cages %d · traps %d · bucket %d · garden %d · fattening ×%s"):format(a.level, a.cages, a.traps, a.bucket, a.gardenSpots, tostring(a.peak))) }
if b then
table.insert(l, W(("<b>Lv%d</b> ราคา %s: กระชัง %d · ไซ %d · ถัง %d · แปลงผัก %d · ขุนปลา ×%s"):format(b.level, baht(b.cost), b.cages, b.traps, b.bucket, b.gardenSpots, tostring(b.peak)),
("<b>Lv%d</b> costs %s: cages %d · traps %d · bucket %d · garden %d · fattening ×%s"):format(b.level, baht(b.cost), b.cages, b.traps, b.bucket, b.gardenSpots, tostring(b.peak))))
table.insert(l, money() >= b.cost and W("🟢 เงินพอแล้ว (เกมอาจมีเงื่อนไขอื่น เช่น ต้องจุติก่อนขึ้นระดับสูง)", "🟢 You can afford it (high levels may need a rebirth)") or W("ยังขาดอีก " .. baht(b.cost - money()), "You need " .. baht(b.cost - money()) .. " more"))
end
return { text = table.concat(l, "\n"), buttons = b and not Cfg.AutoUpgradeRaft and { B("เปิดอัปเกรดแพอัตโนมัติ", "Turn on auto upgrade", function() Cfg.AutoUpgradeRaft = true; paintToggles() end) } or nil }
end
KB.veg = function()
local G = mod("Garden")
if not (G and G.PLANTS) then return nil end
local t = {}
for _, p in ipairs(G.PLANTS) do
local h
if p.kind == "perm" then h = p.qty * p.sell * 3600 / p.every
elseif p.kind == "multi" then h = (p.n * p.qty * p.sell - p.seed) * 3600 / (p.first + (p.n - 1) * p.every)
else h = (p.qty * p.sell - p.seed) * 3600 / p.first end
table.insert(t, { p = p, h = h })
end
table.sort(t, function(a, b) return a.h > b.h end)
local K = { once = W("เก็บครั้งเดียว", "one harvest"), multi = W("เก็บหลายรอบ", "several harvests"), perm = W("เก็บได้ตลอด", "permanent") }
local l = { W("<b>ผักที่กำไรดีสุดต่อ 1 แปลง</b> (ประมาณต่อชั่วโมง)", "<b>Best crops per spot</b> (approx. per hour)") }
for i = 1, math.min(6, #t) do table.insert(l, ("%d. %s  ≈%s · %s %s · %s"):format(i, tr(t[i].p.nameKey), baht(t[i].h), W("เมล็ด", "seed"), baht(t[i].p.seed), K[t[i].p.kind] or "")) end
table.insert(l, W("เมล็ดหายากมาไม่บ่อย ร้านเติมของทุก " .. math.floor((G.RESTOCK_SEC or 300) / 60) .. " นาที · ขายผักที่ร้านข้าวใกล้ตลาดนัด", "Rare seeds appear less often; the shop restocks every " .. math.floor((G.RESTOCK_SEC or 300) / 60) .. " min"))
return { text = table.concat(l, "\n"), buttons = not Cfg.AutoGarden and { B("เปิดทำสวนอัตโนมัติ", "Turn on Auto Garden", function() Cfg.AutoGarden = true; paintToggles() end) } or nil }
end
KB.crab = function()
local C, Z = mod("CrabTrap"), mod("Zones")
if not (C and C.Catches and C.ZoneTables) then return nil end
local t = {}
for z, tb in pairs(C.ZoneTables) do
local v = 0
for k, c in pairs(tb.Fish or tb.Chunk or {}) do v += c * ((C.Catches[k] and C.Catches[k].price) or 0) end
if Z and Z[z] then table.insert(t, { n = tr(Z[z].nameKey), v = v }) end
end
table.sort(t, function(a, b) return a.v > b.v end)
local o = {}
for _, k in ipairs(C.CatchOrder or {}) do table.insert(o, 1, tr(C.Catches[k].nameKey)) end
local zn = {}
for i = 1, math.min(3, #t) do table.insert(zn, t[i].n) end
return { text = table.concat({ W("<b>ไซปูให้ได้ของแพง</b>", "<b>Crab traps: better catches</b>"),
W("ของแพงสุดไปถูกสุด: ", "Most to least valuable: ") .. table.concat(o, " > "),
W("วางที่คุ้มสุดเรียงตามนี้: ", "Best places: ") .. table.concat(zn, ", "),
W("ใช้ปลาตัวเล็กเป็นเหยื่อ จับได้บ่อยและได้ของดีกว่าเหยื่อก้อน", "Use a small fish as bait: better odds than chunk bait"),
W(("1 ลูกจุได้ %d ตัว รอให้ใกล้เต็มก่อนกู้"):format(C.CAPACITY or 6), ("A trap holds %d, wait until it is nearly full"):format(C.CAPACITY or 6)) }, "\n") }
end
KB.fruit = function()
local P = mod("PriceBoard")
local unit, l, rows = {}, {}, {}
for _, x in ipairs(P and P.ROWS or {}) do unit[x.type] = tonumber(x.unitKg) end
local ok, err = low(function()
for _, t in pairs(OrchardCfg) do
if type(t) == "table" then
for id, x in pairs(t) do
if type(x) == "table" and tonumber(x.basePricePerKg) and x.nameKey then
local okP, p = pcall(OrchardCfg.pricePerKg, x)
local m = tonumber(game:GetService("ReplicatedStorage"):GetAttribute("OrchardMarket_" .. tostring(id))) or 1
table.insert(rows, { id = id, n = tr(x.nameKey), p = (okP and tonumber(p) or x.basePricePerKg) * m, m = m })
end
end
end
end
end)
if not ok then error(err) end
if #rows == 0 then return nil end
table.sort(rows, function(a, b) return a.p * (unit[a.id] or 1) > b.p * (unit[b.id] or 1) end)
table.insert(l, W("<b>ราคาผลไม้ที่โรงรับซื้อตอนนี้</b>", "<b>Fruit prices at the buyer now</b>"))
local seen = {}
for _, r in ipairs(rows) do
if not seen[r.n] then
seen[r.n] = true
table.insert(l, ("• %s  %s%s%s"):format(r.n, baht(r.p), W("/กก.", "/kg"), unit[r.id] and (W(" · ลูกละราว ", " · about ") .. baht(r.p * unit[r.id])) or ""))
end
end
local q, qm = tonumber(LP:GetAttribute("OrchardQuotaLeft")), tonumber(LP:GetAttribute("OrchardQuotaMax"))
local share = tonumber(OrchardCfg.Market and OrchardCfg.Market.OVER_SHARE) or 0.1
if q then table.insert(l, W("โควตาราคาเต็มวันนี้เหลือ ", "Full-price quota left today: ") .. baht(q) .. (qm and (" / " .. baht(qm)) or "")) end
table.insert(l, W(("เกินโควตาแล้วได้ %d%% ของราคา · อัปแพแล้วโควตาเพิ่ม"):format(math.floor(share * 100 + 0.5)), ("Over quota you get %d%% of the price. A bigger raft raises it"):format(math.floor(share * 100 + 0.5))))
table.insert(l, W("ทุเรียน ปาล์ม สะตอ ในสวน = ลัก คนสวนเห็นได้ดาว", "Orchard fruit counts as stealing: being seen gives a star"))
return { text = table.concat(l, "\n") }
end
KB.stats = function()
local ok, h = pcall(VH.perHour)
return { text = table.concat({ W("<b>สถานะตอนนี้</b>", "<b>Right now</b>"), W("เงิน ", "Money ") .. baht(money()),
W("ได้ปลา ", "Fish ") .. Stats.caught .. W(" · หลุด ", " · lost ") .. Stats.lost .. W(" · ขาย ", " · sales ") .. Stats.sold .. W(" รอบ", ""),
ok and tonumber(h) and (W("รายได้ต่อชั่วโมง ≈", "Per hour ≈") .. baht(h)) or W("รายได้ต่อชั่วโมงจะขึ้นหลังฟาร์มสักพัก", "Hourly income shows after farming a while"),
W("ทำอยู่: ", "Doing: ") .. statusText }, "\n") }
end
local TOPIC = {
codes = { "โค้ด", "โค๊ด", "code", "คูปอง" }, rebirthHow = { "จุติ", "rebirth" }, thief = { "ลักไซ", "ขโมยไซ", "ป้ายโจร" }, jailEscape = { "แหกคุก", "ออกจากคุก", "หนีคุก" }, goldDurian = { "ทุเรียนทอง" }, trash = { "ขยะ", "ของเก่า" }, jelly = { "กะพรุน" }, cookRaft = { "ทำกับข้าว", "ทำอาหาร" }, skins = { "สกิน" }, bikePaint = { "สีรถ" }, palmCoco = { "มะพร้าว" }, xmasgift = { "ซานต้า", "คริสต์มาส", "คริสมาส", "กล่องของขวัญ", "อีเวนต์", "อีเว้น", "กิจกรรม", "santa", "xmas", "christmas", "event" }, law = { "ติดดาว", "ลดดาว", "โดนจับ", "ติดคุก", "wanted", "ตำรวจ", "กฎหมาย", "police", "คุก", "ประกัน" },
cage = { "อาหารปลา", "กระชัง", "ขุนปลา", "เลี้ยงปลา", "cage" }, night = { "กลางคืน", "ไฟฉาย", "night" }, fuelBoat = { "เติมน้ำมัน", "น้ำมันหมด", "น้ำมันเรือ", "ปั๊มเรือ", "boat fuel" }, fuelBike = { "น้ำมันรถ", "เติมน้ำมันรถ" },
garden = { "สวนผัก", "ปลูกผัก", "รดน้ำ", "garden" }, seedPacks = { "ซองเมล็ด", "seed pack" }, orchard = { "ทุเรียน", "สวนผลไม้", "สะตอ", "ปาล์ม", "durian" }, giantDurian = { "ทุเรียนยักษ์" },
rubber = { "น้ำยาง", "ขี้ยาง" }, rubberJob = { "กรีดยาง", "rubber" }, crab = { "ไซปู", "วางไซ", "crab" }, spear = { "ฉมวก", "ดำน้ำ", "spear" }, legendFish = { "ปลาตำนาน", "legend" },
raftUp = { "อัปแพ", "อัพแพ", "อัปเกรดแพ" }, decor = { "แต่งแพ", "ของแต่ง" }, food = { "กินอะไร", "กินเบ็ดไว", "อาหาร", "หิว", "กินข้าว", "food" }, quests = { "เควส", "ภารกิจ", "quest" }, mail = { "จดหมาย", "mail" },
gifts = { "ของขวัญ", "gift" }, party = { "ปาร์ตี้", "เล่นกับเพื่อน", "party" }, buyBike = { "ซื้อรถ", "มอเตอร์ไซค์", "มอไซ" }, buyBoat = { "ซื้อเรือ" }, daily = { "รางวัลรายวัน", "ล็อกอิน", "daily" },
betta = { "ปลากัด", "betta" }, guns = { "ปืน", "gun" }, sellCap = { "โควตา", "โควต้า", "quota" }, illegal = { "ผิดกฎหมาย", "illegal" }, sell = { "ขายที่ไหน", "ขายตรงไหน", "where to sell" },
findPlaces = { "หาร้าน", "แผนที่", "map" }, rentals = { "เช่า", "rent" }, boosts = { "บูสต์", "บูส", "boost" }, cobra = { "งูจงอาง", "งู", "cobra" }, climb = { "ปีน", "climb" }, bookRewards = { "สมุดปลา", "fish book" },
swim = { "ว่ายน้ำ", "จมน้ำ", "swim" }, photo = { "ถ่ายรูป", "photo" }, speaker = { "ลำโพง", "เปิดเพลง", "radio" }, autoFish = { "ตกปลาออโต้ของเกม", "การ์ดตกปลา" },
}
local STOP = { "ยังไง", "อย่างไร", "ทำไง", "วิธี", "ครับ", "คับ", "ค่ะ", "คะ", "อยากรู้", "อยาก", "ผม", "หน่อย", "อะไร", "ไหม", "มั้ย", "ช่วย", "บอก", "คือ", "ที่ไหน", "ตรงไหน", "เท่าไหร่", "เท่าไร", "ให้ได้", "บ้าง", "ต้อง", "ควร", "ฟังชั่น", "ฟังก์ชัน", "สคริปต์", "script", "ในเกม", "เกมส์", "เกม",
"how do i", "how to", "what is", "where", "the ", "please" }
local function grams(s)
s = s:lower():gsub("[%s%p]+", "")
local cp, set, n = {}, {}, 0
pcall(function() for _, c in utf8.codes(s) do table.insert(cp, utf8.char(c)) end end)
for i = 1, #cp - 2 do
local g = cp[i] .. cp[i + 1] .. cp[i + 2]
if not set[g] then set[g] = true; n += 1 end
end
return set, n
end
local function topicText(t)
local l, v = {}, nil
if tostring(t.id):find("rebirth", 1, true) then pcall(function() v = mod("Guide").rebirthNumbers(tonumber(LP:GetAttribute("Rebirths")) or 0) end) end
for i, s in ipairs(t.steps or {}) do
local a = AI.mobile and s.tTouch or s.t
local b = AI.mobile and s.sTouch or s.s
local line = ("%d. %s"):format(i, tr(a, v))
if b then line = line .. "\n    " .. tr(b, v) end
if type(s.go) == "table" and s.go.name then line = line .. "  📍" .. tr(s.go.name) end
table.insert(l, line)
end
if t.warn then table.insert(l, "⚠ " .. tr(t.warn)) end
return table.concat(l, "\n")
end
KB.docs = function()
local lang = en() and "en" or "th"
if KB.cache and KB.cacheLang == lang then return KB.cache end
local docs = {}
local G = mod("Guide")
if G then
local ok, list = low(G.list)
if not (ok and type(list) == "table" and #list > 0) then list = G.TOPICS end
for _, t in ipairs(list or {}) do
low(function()
local body = topicText(t)
if body ~= "" then table.insert(docs, { kind = "game", id = t.id, title = tr(t.title), body = body }) end
end)
end
end
pcall(function()
local X = mod("XmasGift")
if not X or game:GetService("ReplicatedStorage"):GetAttribute(X.LIVE_ATTR) ~= true then return end
local wn = { Catch = W("ตกปลาเอง", "manual fishing"), CatchAuto = W("ตกปลาออโต้ของเกม", "in-game auto fishing"), TrapPull = W("กู้ไซปู", "crab traps"), Durian = W("ทุเรียน", "durian"), Harvested = W("เก็บผัก", "harvest"),
CoconutTwist = W("บิดมะพร้าว", "coconuts"), RubberTap = W("กรีดยาง", "rubber"), BettaScooped = W("ช้อนปลากัด", "betta"), JellyCaught = W("กะพรุน", "jellyfish"), JunkSold = W("ขายของเก่า", "junk"), BuffetServe = W("เสิร์ฟบุฟเฟต์", "buffet") }
local t = {}
for k, v in pairs(X.WEIGHTS) do table.insert(t, { k = wn[k] or k, v = v }) end
table.sort(t, function(a, b) return a.v > b.v end)
local o = {}
for i = 1, math.min(7, #t) do table.insert(o, t[i].k .. " +" .. t[i].v) end
local p = {}
for i = #X.TIERS, 2, -1 do table.insert(p, baht(X.TIERS[i].pay) .. " (" .. X.TIERS[i].pct .. "%)") end
table.insert(docs, { kind = "game", id = "xmasgift", title = W("🎄 กล่องซานต้า (อีเวนต์)", "🎄 Santa boxes (event)"), body = table.concat({
W("1. ทำงานอะไรก็ได้ให้หลอดเต็ม " .. X.METER_FULL .. " = ได้ 1 กล่อง", "1. Fill the meter (" .. X.METER_FULL .. ") by playing = 1 box"), "    " .. table.concat(o, " · "),
W("2. เอาไปเปิดที่ลานกล่องซานต้า ในตลาดนัด", "2. Open it at the Santa plaza by the market"),
W("3. วันละไม่เกิน " .. X.DAY_CAP .. " กล่อง (ตกปลาออโต้ของเกมไม่เกิน " .. X.AUTO_DAY_CAP .. ")", "3. Up to " .. X.DAY_CAP .. " a day (in-game auto fishing " .. X.AUTO_DAY_CAP .. ")"),
W("4. เงินในกล่อง: ", "4. Cash inside: ") .. table.concat(p, ", ") }, "\n") })
end)
for _, g in ipairs(AI.GUIDE or {}) do table.insert(docs, { kind = "script", title = W(g[1], g[2]), body = W(g[3], g[4]) }) end
for _, x in ipairs(KB.ctl) do table.insert(docs, { kind = "ctl", ctl = x, title = W(x.th, x.en), body = W(x.dth, x.den) or "" }) end
local df = {}
for _, d in ipairs(docs) do
d.gt, d.gtn = grams(d.title)
d.g = grams(d.title .. " " .. d.body)
for k in pairs(d.g) do df[k] = (df[k] or 0) + 1 end
end
KB.df, KB.cache, KB.cacheLang = df, docs, lang
return docs
end
KB.search = function(text)
local docs = KB.docs()
local q = text
for _, s in ipairs(STOP) do q = q:gsub(s:gsub("%p", "%%%0"), " ") end
local qg, qn = grams(q)
local want = {}
local hits = {}
for id, keys in pairs(TOPIC) do
for _, k in ipairs(keys) do if text:find(k, 1, true) then table.insert(hits, { id = id, k = k }) end end
end
for _, a in ipairs(hits) do
local inner = false
for _, b in ipairs(hits) do if #b.k > #a.k and b.k:find(a.k, 1, true) then inner = true end end
if not inner then want[a.id] = math.max(want[a.id] or 0, 0.5 + #a.k / 60) end
end
local ctlWant = {}
for key, keys in pairs({ AutoRejoin = { "หลุด", "กลับเข้าเกม", "เข้าเกมใหม่", "rejoin" }, AntiAFK = { "afk", "กันเตะ", "โดนเตะ" }, FishMinPrice = { "ปลาราคาต่ำ", "ปล่อยปลาถูก" }, No3D = { "จอขาว", "ปิด 3d" }, SellEvery = { "ขายทุก" }, RodChoice = { "เลือกเบ็ด" } }) do
if has(text, keys) then ctlWant[key] = 0.9 end
end
local where = has(text, { "ที่ไหน", "ตรงไหน", "อยู่ไหน", "ที่ใด", "where" })
local auto = has(text, { "ออโต้", "อัตโนมัติ", "สคริปต์", "สคริป", "ฟังชั่น", "ฟังก์ชัน", "ฟังชัน", "สวิตช์", "แท็บ", "auto", "script" })
local total = 0
for g in pairs(qg) do total += math.log(1 + #docs / ((KB.df[g] or 0) + 1)) end
local out = {}
for _, d in ipairs(docs) do
local s, t, th = 0, 0, 0
if qn > 0 then
for g in pairs(qg) do
local w = math.log(1 + #docs / ((KB.df[g] or 0) + 1))
if d.g[g] then s += w end
if d.gt[g] then t += w; th += 1 end
end
end
local sc = total > 0 and (s * 0.6 + t * 0.5) / total or 0
if d.gtn > 0 then sc += 0.25 * th / d.gtn end
if d.kind == "ctl" and d.ctl.key and ctlWant[d.ctl.key] then sc += ctlWant[d.ctl.key] end
if d.kind == "game" and want[d.id] then sc += want[d.id] end
if sc > 0.1 then
if auto then sc += d.kind == "game" and -0.35 or 0.35 elseif where and d.kind == "game" then sc += 0.35 end
end
if sc > 0 then table.insert(out, { d = d, s = sc }) end
end
table.sort(out, function(a, b) return a.s > b.s end)
return out
end
local function esc(s) return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")) end
KB.show = function(d)
if d.kind == "ctl" then
local x = d.ctl
local page = AI.pages and AI.pages[x.page] or "?"
local v = Cfg[x.key]
local l = { "<b>" .. esc(d.title) .. "</b>" }
if d.body ~= "" then table.insert(l, esc(d.body)) end
table.insert(l, W("📍 อยู่ในแท็บ: ", "📍 Tab: ") .. esc(page))
local bt
if x.kind == "toggle" then
table.insert(l, v and W("ตอนนี้: ✅ เปิดอยู่", "Now: ✅ on") or W("ตอนนี้: ⬜ ปิดอยู่", "Now: ⬜ off"))
if AI.setToggle then bt = { B(v and "ปิดให้เลย" or "เปิดให้เลย", v and "Turn it off" or "Turn it on", function() AI.setToggle(x.key, not v) end) } end
elseif x.kind == "slider" then table.insert(l, W("ตอนนี้: ", "Now: ") .. tostring(v)) end
return { text = table.concat(l, "\n"), buttons = bt }
end
local src = d.kind == "game" and W("\n<i>จากคู่มือในเกม</i>", "\n<i>From the in-game guide</i>") or W("\n<i>จากคู่มือสคริปต์</i>", "\n<i>From the script guide</i>")
return { text = "<b>" .. esc(d.title) .. "</b>\n" .. esc(d.body) .. src }
end
local MONEY = { "แพง", "ราคาดี", "ราคาสูง", "ได้ราคา", "คุ้ม", "กำไร", "ทำเงิน", "หาเงิน", "รวย", "เงินเยอะ", "ได้เงิน", "เงินไว", "เงินเร็ว", "expensive", "best price", "profit", "make money", "valuable" }
local BROKEN = { "ไม่ขาย", "ไม่เติม", "ไม่ยอม", "ไม่ทำงาน", "ไม่ขยับ", "ไม่เดิน", "ไม่ตก", "ไม่ไป", "ไม่มา", "ตกปลาไม่ได้", "ขายไม่ได้", "เติมไม่ได้", "เดินไม่ได้", "ขับไม่ได้", "ใช้ไม่ได้", "หลุดบ่อย", "ปลาหลุด", "เดินติด", "ขับติด", "ติดกำแพง", "เรือติด", "รถติด", "ค้าง", "บัค", "บั๊ก", "ดึงกลับ", "เหวี่ยงไม่", "วนไปวนมา", "กระโดดอยู่",
"error", "bug", "stuck", "won't", "wont", "doesn't", "not working", "freeze" }
AI.reply = function(raw)
local text = raw:lower()
local topic = AI.topicOf(text)
text = text:gsub("กดค้าง", "กด"):gsub("มอไซค์", "มอเตอร์ไซค์"):gsub("มอไซ", "มอเตอร์ไซค์")
local raftText = text:gsub("แพง", "")
if #text < 60 and has(text, { "สวัสดี", "หวัดดี", "hello", "ขอบคุณ", "thank" }) then
return { kind = "hi", text = W("สวัสดีครับ 😊 ถามได้ทั้งเรื่องเกมและสคริปต์ เช่น \"ตกปลายังไงให้ได้ราคาแพง\" \"ปลูกอะไรคุ้ม\" \"เบ็ดราคาเท่าไหร่\"", "Hi 😊 Ask about the game or the script, e.g. \"best price fish\", \"rod prices\"") }
end
local function try(kind, fn, ...)
local ok, r = pcall(fn, ...)
if not ok then dbg("ai kb", kind .. ": " .. tostring(r)) end
if ok and r then r.kind = kind; return r end
return nil
end
local pay = has(text, MONEY)
if not pay and has(text, BROKEN) then return { kind = "diag", topic = topic } end
if AI.isHowto(text) then return { kind = "howto", topic = topic } end
local r
local veg, crab = has(text, { "ปลูก", "ผัก", "เมล็ด", "crop", "seed", "vegetable" }), has(text, { "ไซปู", "ปู", "วางไซ", "กู้ไซ", "crab" })
if pay and veg then r = try("veg", KB.veg) elseif pay and crab then r = try("crab", KB.crab) end
if r then return r end
if has(text, { "ปลูกอะไร", "ผักอะไร", "ผักตัวไหน", "best crop" }) then r = try("veg", KB.veg); if r then return r end end
local fruit = has(text, { "ทุเรียน", "ผลไม้", "ปาล์ม", "สะตอ", "มะพร้าว", "durian", "fruit" })
if fruit and (pay or has(text, { "ราคา", "กี่บาท", "เท่าไหร่", "เท่าไร", "โควตา", "โควต้า", "price", "quota" })) then r = try("fruit", KB.fruit); if r then return r end end
if not fruit and not has(text, { "ยาง", "rubber" }) then
r = try("species", KB.species, text)
if r then return r end
if pay or has(text, { "ตกที่ไหน", "ตกปลาที่ไหน", "ตกปลาตรงไหน", "ตกตรงไหน", "จุดตกปลา", "จุดไหนดี", "ปลาอะไรดี", "ราคาปลา", "fish price", "best spot", "where to fish" }) then r = try("price", KB.price); if r then return r end end
end
local rod, boat = has(text, { "เบ็ด", "rod" }), has(text, { "เรือ", "boat" })
if has(text, { "ราคา", "กี่บาท", "เท่าไหร่", "เท่าไร", "ซื้อ", "อัปเกรด", "อัพเกรด", "ตัวไหนดี", "อันไหนดี", "price", "cost", "buy", "upgrade" }) then
if rod or boat then r = try("gear", KB.gear, rod and not boat and "rod" or (boat and not rod and "boat" or nil)); if r then return r end end
if has(raftText, { "แพ", "raft" }) then r = try("raft", KB.raft); if r then return r end end
if has(text, { "ซื้ออะไร", "ควรซื้อ", "what to buy" }) then r = try("gear", KB.gear); if r then return r end end
end
if has(text, { "อัปแพ", "อัพแพ", "แพเลเวล", "แพ lv" }) then r = try("raft", KB.raft); if r then return r end end
if has(text, { "ได้เท่าไหร่แล้ว", "รายได้", "ต่อชั่วโมง", "สถิติ", "เงินเท่าไหร่", "income", "per hour", "stats" }) then r = try("stats", KB.stats); if r then return r end end
local ok, list = pcall(KB.search, text)
if not ok then dbg("ai kb", "search: " .. tostring(list)); list = {} end
if list[1] and list[1].s >= 0.42 then
r = KB.show(list[1].d)
r.kind, r.id, r.score = "guide", list[1].d.id or (list[1].d.ctl and list[1].d.ctl.key) or list[1].d.title, list[1].s
r.more = {}
for i = 2, math.min(3, #list) do if list[i].s >= 0.36 then table.insert(r.more, list[i].d) end end
return r
end
r = { kind = "none", more = {}, text = W("ข้อนี้ผมยังไม่มีข้อมูลที่แน่ใจ เลยไม่ขอเดาครับ ลองถามให้เจาะจงขึ้น", "I don't have reliable information on that, so I won't guess. Try being more specific") }
for i = 1, math.min(3, #list) do if list[i].s >= 0.15 then table.insert(r.more, list[i].d) end end
if #r.more > 0 then r.text = r.text .. W(" หรือเลือกเรื่องใกล้เคียงด้านล่าง", ", or pick a related topic below") end
return r
end
end
Cfg._initKB()
Cfg._buildAI = function(u)
local AI, T, FX, new, corner, stroke, L, gui = Cfg._AI, u.T, u.FX, u.new, u.corner, u.stroke, u.L, u.gui
AI.stopMode, AI.VER, AI.pages, AI.GUIDE, AI.setToggle, AI.mobile = u.stopMode, u.VER, u.pages, u.GUIDE, u.setToggle, FX.mobile
local function esc(s) return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")) end
local function P(t) return L(t[1], t[2]) end
local W, H = 372, 440
local order = 0
local win = new("Frame", { Name = "AI", Size = UDim2.fromOffset(W, H), BackgroundColor3 = T.Bg, BorderSizePixel = 0, Active = true, Visible = false, ZIndex = 70,
ClipsDescendants = true }, { corner(16), stroke(T.Gold, 1.6, 0.1) })
win.Parent = gui
local sc = new("UIScale", { Scale = 1 })
sc.Parent = win
local function fit()
local a = FX.avail()
sc.Scale = math.min(1, (a.X - 16) / W, (a.Y - 12) / H)
return a
end
local function place(x, y)
local a = fit()
win.Position = UDim2.fromOffset(math.clamp(x, 0, math.max(0, a.X - W * sc.Scale)), math.clamp(y, 0, math.max(0, a.Y - 44 * sc.Scale)))
end
local top = new("Frame", { Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = T.Panel, BorderSizePixel = 0, Active = true, ZIndex = 71 })
top.Parent = win
new("TextLabel", { Size = UDim2.fromOffset(34, 46), Position = UDim2.fromOffset(10, 0), BackgroundTransparency = 1, Text = "🤖", TextSize = 22, Font = u.BOLD, TextColor3 = T.White, ZIndex = 72, Parent = top })
local title = new("TextLabel", { Size = UDim2.new(1, -110, 0, 20), Position = UDim2.fromOffset(46, 5), BackgroundTransparency = 1, TextColor3 = T.GoldLight, TextSize = 16, Font = u.BLACK,
TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 72, Parent = top })
local sub = new("TextLabel", { Size = UDim2.new(1, -110, 0, 16), Position = UDim2.fromOffset(46, 25), BackgroundTransparency = 1, TextColor3 = T.Dim, TextSize = 12, Font = u.MED,
TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 72, Parent = top })
local function mk(parent, txt, size, pos, bg, col, fn, ts)
local b = new("TextButton", { Size = size, Position = pos, BackgroundColor3 = bg, TextColor3 = col, Text = txt, TextSize = ts or 14, Font = u.BOLD, AutoButtonColor = true, BorderSizePixel = 0, ZIndex = 73 }, { corner(9) })
b.Parent = parent
b.MouseButton1Click:Connect(fn)
return b
end
mk(top, "X", UDim2.fromOffset(36, 32), UDim2.new(1, -44, 0, 7), T.Card, T.White, function() AI.show(false) end, 15)
local chat = new("ScrollingFrame", { Size = UDim2.new(1, -16, 1, -152), Position = UDim2.fromOffset(8, 52), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
ScrollBarImageColor3 = T.Gold, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 71 },
{ new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }), new("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 6), PaddingTop = UDim.new(0, 2) }) })
chat.Parent = win
local function toEnd()
task.delay(0.05, function() if chat.Parent then chat.CanvasPosition = Vector2.new(0, 1e6) end end)
task.delay(0.25, function() if chat.Parent then chat.CanvasPosition = Vector2.new(0, 1e6) end end)
end
local jobs = {}
local id0 = nil
do
local get = getthreadidentity or getidentity or getthreadcontext
local ok, v = false, nil
if type(get) == "function" then ok, v = pcall(get) end
if ok and type(v) == "number" then id0 = v end
end
local function ui(fn) table.insert(jobs, fn) end
AI.ui = ui
table.insert(Threads, task.spawn(function()
local set = setthreadidentity or setidentity or setthreadcontext
while Alive do
while #jobs > 0 do
local fn = table.remove(jobs, 1)
task.spawn(function()
if id0 and type(set) == "function" then pcall(set, id0) end
local ok, err = xpcall(fn, debug.traceback)
if not ok then dbg("ai ui", "ERROR " .. tostring(err)) end
end)
end
task.wait()
end
end))
local items = {}
local function bubble(text, me, color)
order += 1
local f = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = me and T.GoldBg or T.Card, BorderSizePixel = 0, LayoutOrder = order, ZIndex = 72 },
{ corner(11), stroke(color or (me and T.GoldDark or T.Line), 1, 0.2), new("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder }),
new("UIPadding", { PaddingTop = UDim.new(0, 9), PaddingBottom = UDim.new(0, 9), PaddingLeft = UDim.new(0, 11), PaddingRight = UDim.new(0, 11) }) })
f.Parent = chat
new("TextLabel", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, RichText = true, TextWrapped = true, Text = text, TextSize = 14, Font = u.MED,
LineHeight = 1.12, TextColor3 = me and T.GoldLight or T.Gray, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 73, LayoutOrder = 1, Parent = f })
table.insert(items, f)
if #items > 40 then local o = table.remove(items, 1); o:Destroy() end
toEnd()
return f
end
local function buttons(f, list)
local row = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, ZIndex = 73 },
{ new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
row.Parent = f
for i, b in ipairs(list) do
local x = mk(row, b.text, UDim2.new(1, 0, 0, 32), UDim2.new(), b.main and T.Gold or T.CardHi, b.main and Color3.fromRGB(30, 22, 10) or T.GoldLight, function() end)
x.LayoutOrder = i
local busy = false
x.MouseButton1Click:Connect(function()
if busy then return end
busy = true
task.spawn(function()
local ok, err = pcall(b.fn, x)
if not ok then bubble(esc("error: " .. tostring(err):sub(1, 120)), false, T.Red) end
task.wait(0.5)
busy = false
end)
end)
end
toEnd()
end
local function copy(text)
local c = { setclipboard, toclipboard, set_clipboard }
for i = 1, 3 do if type(c[i]) == "function" and pcall(c[i], text) then return true end end
return false
end
local function contact()
local rep = AI.report()
local saved = writefile and pcall(writefile, "shawtyX_report.txt", rep)
local copied = copy(rep)
local f = bubble((copied and L("✅ <b>คัดลอกรายงานแล้ว</b> เข้า Discord แล้ววางได้เลย", "✅ <b>Report copied</b>. Paste it in Discord")
or saved and L("✅ บันทึกรายงานไว้ที่ไฟล์ <b>shawtyX_report.txt</b> ในโฟลเดอร์ workspace ของตัวรัน ส่งไฟล์นี้ใน Discord", "✅ Saved to <b>shawtyX_report.txt</b> in your executor's workspace folder. Send it in Discord")
or L("ตัวรันนี้คัดลอกไม่ได้ แคปหน้าจอนี้ส่งใน Discord แทน", "This executor can't copy. Send a screenshot in Discord instead"))
.. "\n<font color=\"#FADE96\">" .. FX.DISCORD .. "</font>\n" .. L("รายงานไม่มีชื่อผู้เล่นหรือไอดี", "The report has no player name or ID"), false, T.GoldDark)
buttons(f, { { text = L("คัดลอกลิงก์ Discord", "Copy Discord link"), fn = function(x) x.Text = FX.copyLink() and L("คัดลอกลิงก์แล้ว", "Link copied") or FX.DISCORD end } })
end
local ICON = { "ℹ️", "⚠️", "🔴" }
local function showFinding(f)
local text = ("%s <b><font color=\"#FADE96\">%s</font></b>\n<b>%s</b> %s\n<b>%s</b> %s"):format(ICON[f.sev], esc(P(f.title)), L("สาเหตุ:", "Cause:"), esc(P(f.cause)), L("วิธีแก้:", "Fix:"), esc(P(f.how)))
if f.dev then text = text .. "\n<font color=\"#F05F5A\"><b>" .. L("⚠ ถ้าแก้แล้วไม่หาย ติดต่อผู้พัฒนา", "⚠ If that doesn't help, contact the developer") .. "</b></font>" end
local b = bubble(text, false, f.sev == 3 and T.Red or (f.sev == 2 and T.Gold or T.Line))
local list = {}
for i, x in ipairs(f.fixes or {}) do
table.insert(list, { text = "🔧 " .. L(x.th, x.en), main = i == 1, fn = function(btn)
btn.Text = L("กำลังแก้...", "Working...")
x.fn()
AI.seen[f.id] = os.clock()
btn.Text = "✅ " .. L(x.th, x.en)
dbg("ai fix", { id = f.id, fix = x.en })
end })
end
if f.dev then table.insert(list, { text = L("📨 ส่งรายงานให้ผู้พัฒนา", "📨 Send report to developer"), fn = contact }) end
if #list > 0 then buttons(b, list) end
end
local thinking = false
local function diagnose(topic, said)
if thinking then return end
thinking = true
if said then bubble(esc(said), true) end
local w = bubble(L("🔍 กำลังตรวจค่าที่ตั้ง สถานะเรือ และเหตุการณ์ล่าสุด...", "🔍 Checking settings, boat state and recent events..."), false)
task.wait(0.5)
local ok, l, c = pcall(AI.scan, topic)
w:Destroy()
if not ok then
bubble(esc("error: " .. tostring(l):sub(1, 120)), false, T.Red)
elseif #l == 0 then
local b = bubble(L("✅ <b>ยังไม่พบความผิดปกติ</b>\nค่าที่ตั้งถูกต้อง สถานะตอนนี้: ", "✅ <b>Nothing wrong found</b>\nSettings look right. Status: ") .. esc(c.last ~= "" and c.last or "-")
.. "\n" .. L("ถ้ายังเห็นว่าผิดปกติ ปล่อยให้เกิดอาการอีกครั้งแล้วกดตรวจใหม่ หรือส่งรายงานให้ผู้พัฒนา", "If it still looks wrong, let it happen again and re-check, or send a report"), false, T.Green)
buttons(b, { { text = L("📨 ส่งรายงานให้ผู้พัฒนา", "📨 Send report to developer"), fn = contact } })
else
bubble(L(("พบ %d เรื่อง เรียงจากสำคัญที่สุด"):format(math.min(#l, 4)), ("Found %d item(s), most important first"):format(math.min(#l, 4))), false)
for i = 1, math.min(#l, 4) do showFinding(l[i]) end
if l[1].sev == 1 and topic then
local b = bubble(L("ถ้าอาการไม่ตรงกับด้านบน ส่งรายงานให้ผู้พัฒนาดูได้", "If that's not it, send the developer a report"), false)
buttons(b, { { text = L("📨 ส่งรายงานให้ผู้พัฒนา", "📨 Send report to developer"), fn = contact } })
end
end
thinking = false
end
local chips = new("ScrollingFrame", { Size = UDim2.new(1, -16, 0, 36), Position = UDim2.new(0, 8, 1, -94), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0, CanvasSize = UDim2.new(),
AutomaticCanvasSize = Enum.AutomaticSize.X, ScrollingDirection = Enum.ScrollingDirection.X, ZIndex = 71 },
{ new("UIListLayout", { Padding = UDim.new(0, 6), FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center }) })
chips.Parent = win
local chipList = {}
local function chip(i, th, en, main, fn)
local b = mk(chips, "", UDim2.fromOffset(0, 30), UDim2.new(), main and T.Gold or T.GoldBg, main and Color3.fromRGB(30, 22, 10) or T.GoldLight, fn, 13)
b.AutomaticSize = Enum.AutomaticSize.X
b.LayoutOrder = i
new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }).Parent = b
table.insert(chipList, { b = b, th = th, en = en })
end
chip(0, "🔍 ตรวจทั้งหมด", "🔍 Full check", true, function() task.spawn(diagnose, nil, L("ตรวจทั้งหมด", "Full check")) end)
for i, t in ipairs(AI.TOPICS) do chip(i, t.th, t.en, false, function() task.spawn(diagnose, t.id, L(t.th, t.en)) end) end
for i, q in ipairs({ { "💰 ปลาราคาแพง", "💰 Pricey fish", "ตกปลายังไงให้ได้ราคาแพง", "best price fish" }, { "🛒 ควรซื้ออะไร", "🛒 What to buy", "ควรซื้ออะไร", "what to buy" },
{ "🌱 ปลูกอะไรคุ้ม", "🌱 Best crops", "ปลูกอะไรคุ้ม", "best crop" } }) do
chip(50 + i, q[1], q[2], false, function() AI.ask(L(q[3], q[4])) end)
end
chip(90, "📨 ติดต่อผู้พัฒนา", "📨 Contact developer", false, function() contact() end)
local box = new("TextBox", { Size = UDim2.new(1, -86, 0, 38), Position = UDim2.new(0, 8, 1, -48), BackgroundColor3 = T.Card, TextColor3 = T.White, PlaceholderColor3 = T.Dim, Text = "", TextSize = 14, Font = u.MED,
ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 72 },
{ corner(10), stroke(T.Line, 1, 0.1), new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 8) }) })
box.Parent = win
local busyAsk = false
local function answer(s)
ui(function() bubble(esc(s), true) end)
local ok, r = xpcall(AI.reply, debug.traceback, s)
if not ok then
dbg("ai reply", "ERROR " .. tostring(r))
r = { kind = "none", text = L("ขอโทษครับ ตอบข้อนี้ไม่สำเร็จ ส่งรายงานให้ผู้พัฒนาได้", "Sorry, that one failed. You can send a report") }
else dbg("ai reply", { q = s, kind = r.kind, id = r.id, topic = r.topic }) end
if r.kind == "diag" then ui(function() diagnose(r.topic) end); return end
if r.kind == "howto" then
local l, fix = AI.howto(r.topic)
r = { kind = "howto", buttons = fix and { fix } or nil,
text = "<b><font color=\"#FADE96\">" .. L("ต้องเปิดตามนี้ (✅ = เปิดอยู่แล้ว)", "Turn these on (✅ = already on)") .. "</font></b>\n" .. esc(table.concat(l, "\n")) }
end
ui(function() AI.showAnswer(r) end)
end
local function ask(s)
if busyAsk or not s:match("%S") then return end
busyAsk = true
task.spawn(function()
local ok, err = pcall(answer, s)
busyAsk = false
if not ok then dbg("ai reply", "ERROR " .. tostring(err)) end
end)
end
local function send()
local s = box.Text
if busyAsk then return end
box.Text = ""
ask(s)
end
AI.showAnswer = function(r)
local f = bubble(r.text, false, r.kind == "none" and T.Line or T.GoldDark)
dbg("ai shown", { kind = r.kind, id = r.id, len = #r.text })
local list = {}
for i, b in ipairs(r.buttons or {}) do
table.insert(list, { text = "🔧 " .. L(b.th, b.en), main = i == 1, fn = function(x) b.fn(); x.Text = "✅ " .. L(b.th, b.en) end })
end
for _, d in ipairs(r.more or {}) do
table.insert(list, { text = "📖 " .. d.title, fn = function()
local ok, r2 = pcall(AI.KB.show, d)
if ok then ui(function() AI.showAnswer(r2) end) end
end })
end
if r.kind == "none" then table.insert(list, { text = L("📨 ถามผู้พัฒนาใน Discord", "📨 Ask the developer on Discord"), fn = function(x) x.Text = FX.copyLink() and L("คัดลอกลิงก์แล้ว", "Link copied") or FX.DISCORD end }) end
if #list > 0 then buttons(f, list) end
task.delay(0.32, function()
if f.Parent and f.AbsoluteSize.Y > chat.AbsoluteSize.Y - 50 * sc.Scale then
chat.CanvasPosition = Vector2.new(0, math.max(0, chat.CanvasPosition.Y + f.AbsolutePosition.Y - chat.AbsolutePosition.Y - 6))
end
end)
end
AI.ask = ask
local sendB = mk(win, "", UDim2.fromOffset(64, 38), UDim2.new(1, -72, 1, -48), T.Gold, Color3.fromRGB(30, 22, 10), send)
box.FocusLost:Connect(function(enter) if enter then send() end end)
local a0 = FX.avail()
local orb = new("Frame", { Size = UDim2.fromOffset(46, 46), Position = UDim2.fromOffset(18, math.floor(a0.Y * 0.28) + 62), BackgroundColor3 = T.Bg, BorderSizePixel = 0, Active = true, ZIndex = 65,
Visible = Cfg.AIBubble }, { corner(23), stroke(T.Gold, 1.6, 0.2) })
new("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "🤖", TextSize = 24, Font = u.BOLD, TextColor3 = T.White, ZIndex = 66, Parent = orb })
local dot = new("Frame", { Size = UDim2.fromOffset(14, 14), Position = UDim2.new(1, -12, 0, -2), BackgroundColor3 = T.Red, BorderSizePixel = 0, Visible = false, ZIndex = 67 }, { corner(7) })
dot.Parent = orb
orb.Parent = gui
FX.drag(orb, function() return orb.Position end, function(x, y)
local a = FX.avail()
orb.Position = UDim2.fromOffset(math.clamp(x, 0, math.max(0, a.X - 46)), math.clamp(y, 0, math.max(0, a.Y - 46)))
end, function() AI.show(not win.Visible) end)
FX.drag(top, function() return win.Position end, place)
local function relang()
title.Text = L("AI ผู้ช่วย shawtyX", "shawtyX AI Helper")
sub.Text = L("ตรวจบัค · ตอบคำถามเกมและสคริปต์", "Finds bugs · answers questions")
box.PlaceholderText = L("ถามเรื่องเกมหรือสคริปต์ได้เลย", "Ask about the game or script")
sendB.Text = L("ส่ง", "Send")
for _, x in ipairs(chipList) do x.b.Text = L(x.th, x.en) end
orb.Visible = Cfg.AIBubble
end
relang()
AI.relang = relang
local greeted = false
AI.show = function(on)
win.Visible = on
if not on then return end
dot.Visible = false
if not greeted then
greeted = true
local a = fit()
place(a.X - W * sc.Scale - 10, math.max(4, (a.Y - H * sc.Scale) / 2))
bubble(L("สวัสดีครับ ผมคือ AI ผู้ช่วยของ shawtyX 🤖\nกดปุ่มอาการด้านล่าง หรือพิมพ์บอกได้เลย ผมจะดูค่าที่ตั้งและสถานะจริงของคุณ แล้วบอกว่าติดตรงไหน ต้องเปิดหรือปิดอะไร\nถามเรื่องเกมก็ได้ เช่น \"ตกปลายังไงให้ได้ราคาแพง\" \"ปลูกอะไรคุ้ม\"",
"Hi, I'm the shawtyX AI helper 🤖\nTap a symptom below or type it. I check your real settings and status, then tell you what to turn on or off"), false)
else place(win.Position.X.Offset, win.Position.Y.Offset) end
if AI.pending then local f = AI.pending; AI.pending = nil; showFinding(f) end
toEnd()
end
AI.alert = function(f)
if win.Visible then showFinding(f)
else
AI.pending = f
dot.Visible = true
u.notify(L("AI พบปัญหา: ", "AI found: ") .. P(f.title) .. L(" · กด 🤖", " · tap 🤖"))
end
end
track(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() if win.Visible then place(win.Position.X.Offset, win.Position.Y.Offset) end end))
end
local function BuildUI()
Cfg.Lang     = "th"
Cfg.UIScale  = 1
Cfg.FpsCap   = 60
Cfg.LowGfx, Cfg.NoShadow, Cfg.NoEffects, Cfg.NoParticles = false, false, false, false
Cfg.NoTextures, Cfg.LowMaterial, Cfg.LowWater, Cfg.No3D = false, false, false, false
pcall(Cfg._load)
local function L(th, en) return Cfg.Lang == "en" and (en or th) or th end
local STATUS_EN = {
{ "เรียกเรือ...", "Calling boat..." }, { "ขึ้นเรือ...", "Boarding..." }, { "ออกเรือไปทะเลลึกไกล", "Sailing to Far Deep," },
{ "ออกเรือไปทะเลลึก", "Sailing to Deep Sea," }, { "ออกเรือไปเกาะหิน", "Sailing to Rock Island," }, { "ออกเรือไปเกาะตาปูน", "Sailing to Koh Tapun," }, { "ออกเรือไปทะเลเปิด", "Sailing to Open Sea," },
{ "เก็บปลาเข้าลังเรือ...", "Storing fish in the boat crate..." }, { "ปลาเต็มเรือ กลับไปขาย...", "Boat full, heading back to sell..." },
{ "กลับท่าเรือ", "Returning to dock," }, { "ขึ้นท่าไปหาแม่ค้า...", "Walking to the fish buyer..." }, { "รีเซ็ตตัวกลับแพ...", "Resetting to raft..." },
{ "เรียกรถพ่วง...", "Calling sidecar..." }, { "ขี่รถเข้าสวนทุเรียน", "Riding into the orchard," }, { "ขี่รถไปสวนทุเรียน", "Riding to the orchard," },
{ "สอยทุเรียน...", "Cutting durian..." }, { "ใส่ทุเรียนลงตะกร้ารถ...", "Loading the basket..." }, { "มีคนสวน/ตำรวจ ขับหนี!", "Owner/police! Driving away" },
{ "ขับหนี", "Escaping," }, { "ขับไปโรงรับซื้อ", "Driving to the buyer," }, { "ขับไปขายทุเรียน...", "Driving to sell durian..." },
{ "รอทุเรียนออกลูก / คนสวนเดินห่าง...", "Waiting for fruit / owner to move away..." }, { "เติมน้ำมัน", "Refueling" },
{ "หาแม่ค้าปลาไม่เจอ", "Fish market not found" }, { "ไปขายที่พ่อค้าผลไม้/ยาง...", "Going to fruit/rubber buyer..." },
{ "แม่ค้าชั่งปลาให้คนอื่นอยู่ รอคิว...", "Buyer is busy, waiting..." }, { "เรือจริงยังอยู่ไกล รอลุงเรือลากมาส่ง...", "Boat is still far, waiting for the tow..." }, { "ขายปลาแล้ว", "Fish sold" }, { "ขายปูแล้ว", "Crabs sold" }, { "ขายปูไม่ได้", "Can't sell crabs" },
{ "ขายแล้ว", "Sold" }, { "ขายไม่ได้", "Can't sell" }, { "ไม่มีของให้ขาย", "nothing to sell" },
{ "ไม่มี ", "No " }, { "ไปตลาดปลา...", "Heading to the fish market..." }, { "ไปพ่อค้าผลไม้ไม่ถึง", "Can't reach the fruit buyer" }, { "ไปแม่ค้าปลาไม่ถึง", "Can't reach the fish market" },
{ "กำลังไปขายปลา...", "Going to sell fish..." }, { "ใส่ปลาลงถัง...", "Putting fish in bucket..." },
{ "ปล่อยปลาที่ถืออยู่...", "Releasing held fish..." }, { "มือเต็ม: เปิด Auto Sell หรือ ปล่อยปลา", "Hands full: enable Auto Sell or Release" },
{ "ถังเต็ม: เปิด \"ขายเมื่อถังเต็ม\" หรือกด ขายตอนนี้", "Bucket full: turn on \"Auto Sell When Full\" or press Sell Now" },
{ "หันหาน้ำแล้ว เหวี่ยงใหม่...", "Turned to water, recasting..." },
{ "เจ้าของอยู่ในระยะได้ยิน ข้ามลูกนี้", "Owner within hearing range, skipping this fruit" },
{ "เจ้าของเดินเข้าใกล้ ยกเลิกสอย", "Owner approaching, cut cancelled" },
{ "เจ้าของเดินเข้ามา หนีต่อ...", "Owner coming closer, moving away..." },
{ "รอเจ้าของสวนเดินห่าง (มีผล", "Waiting for owners to move away (" }, { "ลูก แต่เจ้าของอยู่ใกล้)", "fruit, but owners are near)" }, { "ไม่มีน้ำรอบตัว ไปยืนริมน้ำ", "no water nearby, stand at the shore" },
{ "ไม่พบเบ็ดใน Backpack", "No rod in Backpack" }, { "เหวี่ยงไม่สำเร็จ", "Cast failed" }, { "เหวี่ยงไม่ได้", "Can't cast" },
{ "ชาร์จเบ็ด...", "Charging cast..." }, { "รอปลากินเหยื่อ...", "Waiting for a bite..." }, { "ตวัดเบ็ดพลาด", "Hook missed" },
{ "กำลังดึงปลา...", "Reeling..." }, { "ได้ปลา!", "Caught!" }, { "ปลาหลุด", "Fish escaped" },
{ "ไปขายปู...", "Going to sell crabs..." }, { "ไปกู้ไซปู", "Going to trap" }, { "กู้ไม่ได้", "Can't pull" },
{ "กำลังดึงไซ...", "Pulling trap..." }, { "กู้ไซสำเร็จ", "Trap pulled" }, { "กู้ไซพลาด", "Pull failed" },
{ "ยังไม่มีไซในน้ำ (วางไซเองก่อน 1 ครั้ง)", "No traps in water (place one manually first)" },
{ "รอไซเต็ม", "Waiting for traps" }, { "ลูก", "traps" }, { "เก็บไม่ได้", "Can't pick up" }, { "ใน Backpack", "in Backpack" },
{ "ไปที่ต้น", "Going to tree" }, { "สอยไม่สำเร็จ", "Cut failed" }, { "สอยไม่ได้", "Can't cut" }, { "สอย ", "Cutting " },
{ "ถือปลาอยู่ วางปลาก่อน", "Holding a fish, put it away first" }, { "มือไม่ว่าง", "Hands busy" }, { "ถือของอยู่", "carrying" },
{ "ไม่เจอผลไม้ (เข้าใกล้สวนก่อน)", "No fruit found (go near an orchard)" },
{ "ออกจากงานกรีดยางก่อน (มี Job อยู่)", "Quit the rubber job first" }, { "ถือปลาอยู่", "Holding a fish" },
{ "ไม่มีกระป๋องยาง (Rubber Can)", "No Rubber Can" }, { "ไม่มีถ้วยยางเต็ม รอ...", "No full latex cups, waiting..." },
{ "เก็บน้ำยาง...", "Collecting latex..." }, { "เก็บยางไม่ได้", "Can't collect latex" },
{ "ไม่พบโต๊ะรับงานกรีดยาง (ไปใกล้สวนยางก่อน)", "Rubber job desk not found (go near rubber farm)" },
{ "ไปสมัครงานกรีดยาง...", "Signing up for rubber job..." },
{ "executor ไม่มี fireproximityprompt: กดสมัครงานเอง", "Executor lacks fireproximityprompt: sign up manually" },
{ "ยังไม่มีต้นยางว่าง รอ...", "No free rubber tree, waiting..." }, { "เดินไปต้นยาง", "Walking to rubber tree" },
{ "กรีดสำเร็จ", "Tapped" }, { "กรีดไม่ผ่าน", "Tap rejected" }, { "กรีดไม่ได้", "Can't tap" }, { "กรีดยาง...", "Tapping..." },
{ "โหลด SpearRules ไม่ได้", "SpearRules not loaded" }, { "ถังเต็ม: เปิด Auto Sell", "Bucket full: enable Auto Sell" },
{ "ไม่มีปืนฉมวก (SpearGear)", "No spear gun (SpearGear)" },
{ "ไม่เจอปลาในจุดดำน้ำ (ไปเกาะหิน RockIsland)", "No spear fish (go to RockIsland)" },
{ "ดำน้ำไปหาปลา...", "Diving to fish..." }, { "ยิงฉมวก!", "Firing spear!" },
{ "หาแพของเราไม่เจอ", "Own raft not found" }, { "ให้อาหารกระชัง", "Feeding cage" }, { "หาสวนผักของเราไม่เจอ", "Own garden not found" },
{ "ปลูก ", "Planting " }, { "เก็บผัก ", "Harvesting " }, { "ถอนต้นแก่ ", "Uprooting " }, { "ไปขายผัก...", "Going to sell vegetables..." },
{ "อัปเกรดแพ", "Upgrading raft" }, { "กำลังจุติ", "Rebirthing" }, { "กำลังหาเซิร์ฟใหม่...", "Finding a server..." },
{ "ย้ายไปเซิร์ฟ", "Hopping to" }, { "ไม่มีเซิร์ฟว่าง", "No free server" }, { "กลับจุดเดิม...", "Returning..." },
{ "พร้อม", "Ready" },
{ "โดนดึงกลับ ลองใหม่ด้วยช่วง", "Pulled back, retrying with hops of" }, { "รวม", "total" }, { "ครั้ง", "times" },
{ "ใช้วาร์ปทีละช่วงแทน", "using step teleport instead" }, { "เดินไปไม่ได้", "Can't walk there" },
{ "ปลายทางเป็นน้ำ", "target is on water" }, { "ทางผ่านน้ำ", "path crosses water" }, { "หาทางไม่เจอ", "no path" },
{ "ไกลเกินไป", "too far" },
{ "ถึงแล้วโดนดึงกลับ ลดความเร็ว → ช่วง", "Pulled back after arriving, slowing down → hop" },
{ "ลองรอบ", "attempt" },
{ "ถูกเกมดึงกลับ", "Pulled back by the game" },
{ "เดินปกติไปกลางน้ำไม่ได้ (ไซปู/ฉมวกต้องใช้โหมดอื่น)", "Normal walk can't reach open water (use another mode for crab/spear)" },
{ "เดินไปไม่ถึง", "Can't walk there" },
{ "ตัวละครถูกล็อกการเดิน", "Movement is locked" },
{ "หนีออกจากสวน", "fleeing the orchard" }, { "เจ้าของสวนเห็น", "Owner saw you" }, { "ถูกตามจับ", "Wanted" },
{ "ยังไม่มืด", "Not night yet" }, { "รอเจ้าของสวนเดินไปไกล...", "Waiting for the owner to walk away..." },
{ "ติดดาว/ถูกตามจับ รอให้หายก่อนค่อยขโมยต่อ", "Wanted — waiting for it to clear before stealing again" },
{ "รอกลางคืน (ตั้งค่า: ขโมยเฉพาะกลางคืน)", "Waiting for night (Steal at Night Only)" }, { "รอ...", "waiting..." },
{ "กำลังเดิน... เหลือ", "Walking... remaining" },
{ "ทะลุสิ่งกีดขวาง เดินตรงไป", "Ghost walk, heading straight" }, { "เจ้าของสวนอยู่ใกล้", "orchard owner nearby" },
{ "ข้ามรั้วสวน", "crossed the orchard fence" }, { "เจ้าของสวนเข้ามาใกล้ ถอยออก", "Owner approaching, backing off" }, { "ติด", "stuck" }, { "เกิดใหม่ รอโหลดตัวละคร...", "Respawned, waiting for character..." },
}
table.sort(STATUS_EN, function(a, b) return #a[1] > #b[1] end)
local function escPattern(s) return (s:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")) end
local function trStatus(s)
if Cfg.Lang ~= "en" then return s end
for _, p in ipairs(STATUS_EN) do
if s:find(p[1], 1, true) then s = s:gsub(escPattern(p[1]), (p[2]:gsub("%%", "%%%%"))) end
end
return s
end
local T = {
Bg = Color3.fromRGB(9, 9, 11), Panel = Color3.fromRGB(17, 16, 19), Card = Color3.fromRGB(23, 22, 26),
CardHi = Color3.fromRGB(32, 29, 30), Line = Color3.fromRGB(52, 47, 42), White = Color3.fromRGB(250, 246, 238),
Gray = Color3.fromRGB(196, 190, 180), Dim = Color3.fromRGB(140, 132, 120), Red = Color3.fromRGB(240, 95, 90),
Green = Color3.fromRGB(120, 220, 150),
Gold = Color3.fromRGB(214, 176, 92), GoldLight = Color3.fromRGB(250, 222, 150), GoldDark = Color3.fromRGB(140, 102, 45),
GoldBg = Color3.fromRGB(44, 35, 22),
}
local function pickFont(name, fallback)
local ok, f = pcall(function() return Enum.Font[name] end)
return (ok and f) or fallback
end
local F_REG   = pickFont("BuilderSans", Enum.Font.SourceSans)
local F_MED   = pickFont("BuilderSansMedium", Enum.Font.SourceSansSemibold)
local F_BOLD  = pickFont("BuilderSansBold", Enum.Font.SourceSansBold)
local F_BLACK = pickFont("BuilderSansExtraBold", Enum.Font.GothamBlack)
local SZ = { title = 16, desc = 14, body = 15, section = 13, tab = 15, small = 12 }
local WIN_W, WIN_H = 740, 500
local function new(class, props, children)
local o = Instance.new(class)
for k, v in pairs(props or {}) do o[k] = v end
for _, c in ipairs(children or {}) do c.Parent = o end
return o
end
local function corner(r) return new("UICorner", { CornerRadius = UDim.new(0, r) }) end
local function stroke(col, th, tr)
return new("UIStroke", { Color = col, Thickness = th or 1, Transparency = tr or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end
local function tween(o, t, p) TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), p):Play() end
local FX = {}
FX.tw = function(o, t, p, style, dir, rep, rev)
local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out, rep or 0, rev or false), p)
tw:Play()
return tw
end
FX.goldSeq = ColorSequence.new({
ColorSequenceKeypoint.new(0, T.GoldDark), ColorSequenceKeypoint.new(0.45, T.GoldLight), ColorSequenceKeypoint.new(1, T.Gold) })
FX.gold = function(parent, rot)
local g = new("UIGradient", { Rotation = rot or 0, Color = FX.goldSeq })
g.Parent = parent
return g
end
FX.shimmer = function(parent, period, rot)
local g = new("UIGradient", { Rotation = rot or 20, Offset = Vector2.new(-1, 0),
Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.42, 0),
NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(0.58, 0), NumberSequenceKeypoint.new(1, 0) }),
Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, T.Gold), ColorSequenceKeypoint.new(0.42, T.Gold),
ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 248, 225)), ColorSequenceKeypoint.new(0.58, T.Gold),
ColorSequenceKeypoint.new(1, T.GoldDark) }) })
g.Parent = parent
FX.tw(g, period or 2.6, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false)
return g
end
FX.press = function(btn)
local s = new("UIScale", { Scale = 1 })
s.Parent = btn
btn.MouseButton1Down:Connect(function() FX.tw(s, 0.12, { Scale = 0.93 }) end)
btn.MouseButton1Up:Connect(function() FX.tw(s, 0.45, { Scale = 1 }, Enum.EasingStyle.Back) end)
btn.MouseEnter:Connect(function() FX.tw(s, 0.3, { Scale = 1.04 }, Enum.EasingStyle.Back) end)
btn.MouseLeave:Connect(function() FX.tw(s, 0.3, { Scale = 1 }) end)
return s
end
FX.DISCORD = "https://discord.gg/867j76rxUu"
FX.copyLink = function()
local c = { setclipboard, toclipboard, set_clipboard, (type(Clipboard) == "table" and Clipboard.set) or nil }
for i = 1, 4 do
local f = c[i]
if type(f) == "function" and pcall(f, FX.DISCORD) then return true end
end
return false
end
FX.b64 = function(s)
local cr = type(crypt) == "table" and crypt or nil
local c = {
cr and cr.base64decode or nil,
cr and type(cr.base64) == "table" and cr.base64.decode or nil,
base64_decode,
type(base64) == "table" and base64.decode or nil,
}
for i = 1, 4 do
local f = c[i]
if type(f) == "function" then
local ok, r = pcall(f, s)
if ok and type(r) == "string" and #r > 0 then return r end
end
end
local map = {}
local abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
for i = 1, 64 do map[abc:byte(i)] = i - 1 end
local out, n = {}, 0
local bits, val = 0, 0
for i = 1, #s do
local v = map[s:byte(i)]
if v then
val = val * 64 + v
bits += 6
if bits >= 8 then
bits -= 8
local byte = math.floor(val / 2 ^ bits) % 256
n += 1; out[n] = string.char(byte)
val = val % (2 ^ bits)
end
end
end
return table.concat(out)
end
FX.logo = function()
if FX._logoId ~= nil then return FX._logoId or nil end
FX._logoId = false
local gca = getcustomasset or getsynasset
if type(gca) ~= "function" or type(writefile) ~= "function" then return nil end
pcall(function()
local has = type(isfile) == "function" and isfile("shawtyX_logo.png")
if not has and FX.LOGO_B64 then writefile("shawtyX_logo.png", FX.b64(FX.LOGO_B64)) end
local id = gca("shawtyX_logo.png")
if type(id) == "string" and id ~= "" then FX._logoId = id end
end)
return FX._logoId or nil
end
FX.LOGO_B64 = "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"
FX.ripple = function(btn, col)
btn.ClipsDescendants = true
btn.MouseButton1Click:Connect(function()
local m = UserInputService:GetMouseLocation()
local inset = 0
pcall(function() inset = game:GetService("GuiService"):GetGuiInset().Y end)
local x, y = m.X - btn.AbsolutePosition.X, m.Y - inset - btn.AbsolutePosition.Y
if x < 0 or y < 0 or x > btn.AbsoluteSize.X or y > btn.AbsoluteSize.Y then
x, y = btn.AbsoluteSize.X / 2, btn.AbsoluteSize.Y / 2
end
local d = math.max(btn.AbsoluteSize.X, btn.AbsoluteSize.Y) * 2.2
local c = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(0, 0),
BackgroundColor3 = col or T.GoldLight, BackgroundTransparency = 0.55, BorderSizePixel = 0, ZIndex = (btn.ZIndex or 1) + 1 },
{ new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
c.Parent = btn
FX.tw(c, 0.55, { Size = UDim2.fromOffset(d, d), BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
task.delay(0.6, function() c:Destroy() end)
end)
end
local LangReg = {}
local function T2(inst, th, en, prop)
table.insert(LangReg, { inst = inst, th = th, en = en, prop = prop or "Text" })
inst[prop or "Text"] = L(th, en)
return inst
end
local function applyLang()
for _, r in ipairs(LangReg) do if r.inst.Parent then r.inst[r.prop] = L(r.th, r.en) end end
end
local GUI_NAME = "shawtyX_Hub"
local host
pcall(function() if gethui then host = gethui() end end)
if not host then
local ok = pcall(function() local _ = CoreGui:FindFirstChild(GUI_NAME); host = CoreGui end)
if not ok then host = nil end
end
if not host then host = LP:WaitForChild("PlayerGui"); GUI_NAME = "NS_HudExtra" end
pcall(function() local o = host:FindFirstChild(GUI_NAME); if o then o:Destroy() end end)
local gui = new("ScreenGui", { Name = GUI_NAME, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 50 })
if not pcall(function() gui.Parent = host end) or not gui.Parent then gui.Name = "NS_HudExtra"; gui.Parent = LP:WaitForChild("PlayerGui") end
pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)
local Main = new("Frame", {
Size = UDim2.fromOffset(WIN_W, WIN_H), AnchorPoint = Vector2.new(0.5, 0), Active = true,
BackgroundColor3 = T.Bg, BorderSizePixel = 0, ClipsDescendants = true,
}, { corner(16) })
Main.Parent = gui
local UIScaleObj = new("UIScale", { Scale = Cfg.UIScale })
UIScaleObj.Parent = Main
FX.mobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
FX.avail = function()
local a = gui.AbsoluteSize
if a.X > 10 and a.Y > 10 then return a end
local cam = workspace.CurrentCamera
local v = cam and cam.ViewportSize or Vector2.new(1280, 720)
return Vector2.new(v.X, math.max(v.Y - 58, 100))
end
FX.fit = function()
local a = FX.avail()
FX.compact = a.Y < 560 or a.X < 760
if not FX.compact then WIN_W, WIN_H = 740, 500
elseif a.X >= a.Y then WIN_W, WIN_H = 580, 350
else WIN_W, WIN_H = 580, 520 end
local full = math.min(a.X / WIN_W, a.Y / WIN_H)
FX.scale = math.min(math.min(1, full * 0.86) * (Cfg.UIScale or 1), full * 0.97)
return FX.scale
end
FX.place = function(x, y)
local a, sc = FX.avail(), FX.scale
local half = WIN_W * sc / 2
Main.Position = UDim2.fromOffset(
math.clamp(x, math.min(half, a.X / 2), math.max(a.X - half, a.X / 2)),
math.clamp(y, 0, math.max(0, a.Y - 54 * sc)))
end
FX.center = function()
local a = FX.avail()
FX.place(a.X / 2, (a.Y - WIN_H * FX.scale) / 2)
end
FX.fit()
FX.center()
new("UIGradient", { Rotation = 90, Color = ColorSequence.new({
ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 140, 135)) }) }).Parent = Main
local border = stroke(T.Gold, 1.4, 0.15)
border.Parent = Main
do
local g = new("UIGradient", { Rotation = 0, Color = ColorSequence.new({
ColorSequenceKeypoint.new(0, T.GoldDark), ColorSequenceKeypoint.new(0.25, T.GoldLight), ColorSequenceKeypoint.new(0.5, T.GoldDark),
ColorSequenceKeypoint.new(0.75, T.Gold), ColorSequenceKeypoint.new(1, T.GoldDark) }) })
g.Parent = border
FX.tw(g, 6, { Rotation = 360 }, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false)
FX.tw(border, 1.8, { Thickness = 2.4, Transparency = 0 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
end
do
local layer = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 0 })
layer.Parent = Main
for _ = 1, 18 do
local s = math.random(2, 4)
local x0, y0 = math.random(), math.random()
local dot = new("Frame", { Size = UDim2.fromOffset(s, s), Position = UDim2.fromScale(x0, y0), BorderSizePixel = 0, ZIndex = 0,
BackgroundColor3 = (math.random() < 0.5) and T.Gold or T.GoldLight, BackgroundTransparency = 0.55 + math.random() * 0.3 },
{ new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
dot.Parent = layer
local dur = 5 + math.random() * 7
FX.tw(dot, dur, { Position = UDim2.fromScale(math.clamp(x0 + (math.random() - 0.5) * 0.25, 0, 1), math.clamp(y0 - 0.1 - math.random() * 0.25, 0, 1)),
BackgroundTransparency = 0.95 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
end
end
local Top = new("Frame", { Size = UDim2.new(1, 0, 0, 54), BackgroundTransparency = 1, Active = true })
Top.Parent = Main
do
local img = FX.logo()
if img then
local logo = new("ImageLabel", { Size = UDim2.fromOffset(50, 44), Position = UDim2.fromOffset(12, 5), BackgroundTransparency = 1,
Image = img, ScaleType = Enum.ScaleType.Fit })
logo.Parent = Top
local ls = new("UIScale", { Scale = 1 })
ls.Parent = logo
FX.tw(ls, 1.6, { Scale = 1.08 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
FX.tw(logo, 3.2, { Rotation = 4 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
else
local logo = new("TextLabel", { Size = UDim2.fromOffset(24, 24), Position = UDim2.fromOffset(24, 15), BackgroundTransparency = 1,
Text = "◆", TextColor3 = T.White, TextSize = 22, Font = F_BLACK })
logo.Parent = Top
FX.gold(logo, 45)
FX.tw(logo, 8, { Rotation = 360 }, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false)
end
local title = new("TextLabel", {
Size = UDim2.new(0, 130, 1, 0), Position = UDim2.fromOffset(66, 0), BackgroundTransparency = 1,
Text = "shawtyX", TextColor3 = T.White, TextSize = 26, Font = F_BLACK, TextXAlignment = Enum.TextXAlignment.Left,
})
title.Parent = Top
FX.shimmer(title, 3)
local sub = new("TextLabel", {
Size = UDim2.new(0, 330, 1, 0), Position = UDim2.fromOffset(180, 2), BackgroundTransparency = 1,
Text = "NATIVE SOUTHERNER  ·  PREMIUM  ·  v6.26", TextColor3 = T.Gold, TextSize = SZ.small, Font = F_BOLD,
TextXAlignment = Enum.TextXAlignment.Left,
})
sub.Parent = Top
sub.Visible = not FX.compact
FX.topSub = sub
FX.tw(sub, 2.2, { TextTransparency = 0.45 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
end
local function topButton(txt, xOff, w, cb, mx, mw)
local h = 32
if FX.mobile then xOff, w, h = mx or xOff, mw or w, 42 end
local b = new("TextButton", {
Size = UDim2.fromOffset(w or 32, h), Position = UDim2.new(1, xOff, 0.5, -h / 2), BackgroundColor3 = T.Card,
Text = txt, TextColor3 = T.Gold, TextSize = 15, Font = F_BOLD, AutoButtonColor = false,
}, { corner(8), stroke(T.GoldDark, 1, 0.4) })
b.Parent = Top
local hot = (txt == "X") and T.Red or T.Gold
b.MouseEnter:Connect(function() tween(b, 0.2, { BackgroundColor3 = hot, TextColor3 = T.Bg }) end)
b.MouseLeave:Connect(function() tween(b, 0.2, { BackgroundColor3 = T.Card, TextColor3 = T.Gold }) end)
FX.press(b)
FX.ripple(b, T.White)
b.MouseButton1Click:Connect(cb)
return b
end
do
local line = new("Frame", { Size = UDim2.new(1, -40, 0, 1), Position = UDim2.fromOffset(20, 54), BackgroundColor3 = T.White, BorderSizePixel = 0 })
line.Parent = Main
FX.shimmer(line, 2.4, 0)
end
FX.isDrag = function(i, from)
if not from then return false end
if from.UserInputType == Enum.UserInputType.Touch then return i == from end
return i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.MouseButton1
end
FX.drag = function(handle, getPos, setPos, onTap)
local from, p0, m0, far
track(handle.InputBegan:Connect(function(i)
if from then return end
if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
from, m0, p0, far = i, i.Position, getPos(), false
end
end))
track(UserInputService.InputChanged:Connect(function(i)
if not FX.isDrag(i, from) then return end
local d = i.Position - m0
if not far and Vector2.new(d.X, d.Y).Magnitude < 8 then return end
far = true
setPos(p0.X.Offset + d.X, p0.Y.Offset + d.Y)
end))
track(UserInputService.InputEnded:Connect(function(i)
if not from or not FX.isDrag(i, from) then return end
from = nil
if not far and onTap then onTap() end
end))
end
FX.drag(Top, function() return Main.Position end, function(x, y) FX.moved = true; FX.place(x, y) end)
local Body = new("Frame", { Size = UDim2.new(1, 0, 1, -55), Position = UDim2.fromOffset(0, 55), BackgroundTransparency = 1 })
Body.Parent = Main
local stopAll
local setLang
local langBtn = topButton("TH", -120, 40, function() setLang(Cfg.Lang == "th" and "en" or "th") end, -152, 44)
FX.topDiscord = topButton("💬", -166, 40, function()
if FX.copyLink() then
FX.notify(L("คัดลอกลิงก์ Discord แล้ว · วางในเบราว์เซอร์ได้เลย", "Discord link copied · paste it in your browser"))
else
FX.notify(L("คัดลอกไม่ได้ · ดูลิงก์ในแท็บติดต่อ", "Can't copy · see the Contact tab"))
end
end, -202, 44)
FX.topAI = topButton("🤖", -212, 40, function() if Cfg._AI and Cfg._AI.show then Cfg._AI.show(true) end end, -252, 44)
FX.setMini = function(on)
FX.mini = on
if not on then
FX.bubble.Visible = false
Main.Visible, Body.Visible = true, true
FX.tw(Main, 0.45, { Size = UDim2.fromOffset(WIN_W, WIN_H) }, Enum.EasingStyle.Back)
FX.tw(UIScaleObj, 0.35, { Scale = FX.scale }, Enum.EasingStyle.Back)
FX.place(Main.Position.X.Offset, Main.Position.Y.Offset)
elseif FX.mobile or FX.compact then
FX.tw(UIScaleObj, 0.2, { Scale = FX.scale * 0.5 }, Enum.EasingStyle.Quint)
task.delay(0.18, function()
if FX.mini and Main.Parent then Main.Visible = false; FX.bubble.Visible = true end
end)
else
FX.tw(Main, 0.5, { Size = UDim2.fromOffset(WIN_W, 54) }, Enum.EasingStyle.Quint)
task.delay(0.45, function() if FX.mini then Body.Visible = false end end)
end
end
do
local img = FX.logo()
local b = new("Frame", { Size = UDim2.fromOffset(54, 54), Position = UDim2.fromOffset(14, math.floor(FX.avail().Y * 0.28)),
BackgroundColor3 = T.Bg, BorderSizePixel = 0, Active = true, Visible = false, ZIndex = 50 }, { corner(27), stroke(T.Gold, 2, 0.1) })
if img then
new("ImageLabel", { Size = UDim2.fromOffset(42, 38), Position = UDim2.fromOffset(6, 8), BackgroundTransparency = 1, Image = img,
ScaleType = Enum.ScaleType.Fit, ZIndex = 51, Parent = b })
else
new("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "◆", TextColor3 = T.Gold, TextSize = 26,
Font = F_BLACK, ZIndex = 51, Parent = b })
end
b.Parent = gui
FX.bubble = b
FX.drag(b, function() return b.Position end, function(x, y)
local a = FX.avail()
b.Position = UDim2.fromOffset(math.clamp(x, 0, math.max(0, a.X - 54)), math.clamp(y, 0, math.max(0, a.Y - 54)))
end, function() FX.setMini(false) end)
end
topButton("—", -76, 32, function() FX.setMini(not FX.mini) end, -100, 42)
topButton("X", -40, 32, function() stopAll() end, -50, 42)
track(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
FX.fit()
FX.topSub.Visible = not FX.compact
if FX.moved then FX.place(Main.Position.X.Offset, Main.Position.Y.Offset) else FX.center() end
if Main.Visible then
FX.tw(UIScaleObj, 0.25, { Scale = FX.scale })
FX.tw(Main, 0.25, { Size = UDim2.fromOffset(WIN_W, FX.mini and 54 or WIN_H) })
end
local bp = FX.bubble.Position
local a = FX.avail()
FX.bubble.Position = UDim2.fromOffset(math.clamp(bp.X.Offset, 0, math.max(0, a.X - 54)), math.clamp(bp.Y.Offset, 0, math.max(0, a.Y - 54)))
end))
track(UserInputService.InputBegan:Connect(function(i, gp)
if not gp and i.KeyCode == Enum.KeyCode.RightShift then gui.Enabled = not gui.Enabled end
end))
local SideBar = new("ScrollingFrame", {
Size = UDim2.new(0, 170, 1, -86), Position = UDim2.fromOffset(15, 8), BackgroundTransparency = 1, BorderSizePixel = 0,
ScrollBarThickness = 2, ScrollBarImageColor3 = T.Gold, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
})
SideBar.Parent = Body
new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }).Parent = SideBar
local PageHolder = new("Frame", { Size = UDim2.new(1, -210, 1, -20), Position = UDim2.fromOffset(195, 10), BackgroundTransparency = 1 })
PageHolder.Parent = Body
local Pages, TabButtons, tabOrder = {}, {}, 0
FX.holders, FX.tabParts, FX.curTab = {}, {}, nil
local function selectTab(name)
if FX.curTab == name then return end
FX.curTab = name
for n, h in pairs(FX.holders) do
if n == name then
h.Visible = true
h.Position = UDim2.fromOffset(0, 18)
pcall(function() h.GroupTransparency = 1 end)
FX.tw(h, 0.45, { Position = UDim2.fromOffset(0, 0) })
pcall(function() FX.tw(h, 0.35, { GroupTransparency = 0 }) end)
else
h.Visible = false
end
end
for n, b in pairs(TabButtons) do
local active = (n == name)
local parts = FX.tabParts[n]
tween(b, 0.3, { BackgroundColor3 = active and T.GoldBg or T.Panel, TextColor3 = active and T.GoldLight or T.Gray })
if parts then
FX.tw(parts.bar, 0.4, { Size = active and UDim2.new(0, 3, 0.62, 0) or UDim2.new(0, 3, 0, 0) }, Enum.EasingStyle.Back)
FX.tw(parts.pad, 0.3, { PaddingLeft = UDim.new(0, active and 8 or 0) })
parts.stroke.Enabled = active
end
end
end
local function createTab(id, icon, th, en)
tabOrder += 1
local b = new("TextButton", {
Size = UDim2.new(1, -4, 0, 32), BackgroundColor3 = T.Panel, AutoButtonColor = false, LayoutOrder = tabOrder,
TextColor3 = T.Gray, TextSize = SZ.tab, Font = F_BOLD, TextXAlignment = Enum.TextXAlignment.Left,
}, { corner(10) })
T2(b, "  " .. icon .. "  " .. th, "  " .. icon .. "  " .. en)
b.Parent = SideBar
do
local bar = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.new(0, 3, 0, 0),
BackgroundColor3 = T.White, BorderSizePixel = 0 }, { corner(2) })
bar.Parent = b
FX.gold(bar, 90)
local pad = new("UIPadding", { PaddingLeft = UDim.new(0, 0) })
pad.Parent = b
local st = stroke(T.Gold, 1, 0.55)
st.Enabled = false
st.Parent = b
FX.tabParts[id] = { bar = bar, pad = pad, stroke = st }
b.MouseEnter:Connect(function()
if FX.curTab ~= id then tween(b, 0.2, { BackgroundColor3 = T.CardHi, TextColor3 = T.White }); FX.tw(pad, 0.25, { PaddingLeft = UDim.new(0, 5) }) end
end)
b.MouseLeave:Connect(function()
if FX.curTab ~= id then tween(b, 0.25, { BackgroundColor3 = T.Panel, TextColor3 = T.Gray }); FX.tw(pad, 0.25, { PaddingLeft = UDim.new(0, 0) }) end
end)
FX.ripple(b)
end
b.MouseButton1Click:Connect(function() selectTab(id) end)
TabButtons[id] = b
local okCG, holder = pcall(function()
return new("CanvasGroup", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false })
end)
if not okCG or not holder then
holder = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false })
end
holder.Parent = PageHolder
FX.holders[id] = holder
local p = new("ScrollingFrame", {
Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
ScrollBarImageColor3 = T.Gold, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
})
new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }).Parent = p
new("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 2), PaddingTop = UDim.new(0, 2) }).Parent = p
p.Parent = holder
Pages[id] = p
return p
end
local function sideButton(icon, th, en, onClick)
tabOrder += 1
local b = new("TextButton", {
AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 15, 1, -38), Size = UDim2.fromOffset(166, 36),
BackgroundColor3 = Color3.fromRGB(48, 32, 20), AutoButtonColor = false,
TextColor3 = Color3.fromRGB(240, 205, 135), TextSize = SZ.tab, Font = F_BOLD, TextXAlignment = Enum.TextXAlignment.Left,
}, { corner(10), stroke(Color3.fromRGB(170, 125, 70), 1, 0.25) })
T2(b, "  " .. icon .. "  " .. th, "  " .. icon .. "  " .. en)
b.Parent = Body
b.MouseEnter:Connect(function() tween(b, 0.2, { BackgroundColor3 = Color3.fromRGB(75, 50, 30) }) end)
b.MouseLeave:Connect(function() tween(b, 0.2, { BackgroundColor3 = Color3.fromRGB(48, 32, 20) }) end)
FX.shimmer(b, 3.4)
FX.press(b)
FX.ripple(b)
b.MouseButton1Click:Connect(onClick)
return b
end
do
local dot = new("Frame", { Size = UDim2.fromOffset(8, 8), Position = UDim2.new(0, 17, 1, -25), BackgroundColor3 = T.Green, BorderSizePixel = 0 },
{ new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
dot.Parent = Body
FX.tw(dot, 1.1, { BackgroundTransparency = 0.75, Size = UDim2.fromOffset(6, 6), Position = UDim2.new(0, 18, 1, -24) },
Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
end
T2(new("TextLabel", {
Size = UDim2.new(0, 160, 0, 30), Position = UDim2.new(0, 30, 1, -36), BackgroundTransparency = 1,
TextColor3 = T.Dim, TextSize = SZ.small, Font = F_BOLD, TextXAlignment = Enum.TextXAlignment.Left, Parent = Body,
}), FX.mobile and "ออนไลน์ · กด — เพื่อย่อ" or "ออนไลน์ · RShift = ซ่อน", FX.mobile and "ONLINE · tap — to hide" or "ONLINE · RShift to hide")
local itemOrder = 0
local function nextOrder() itemOrder += 1; return itemOrder end
FX.hoverCard = function(c, st)
c.MouseEnter:Connect(function()
tween(c, 0.25, { BackgroundColor3 = T.CardHi })
tween(st, 0.25, { Color = T.Gold, Transparency = 0.25 })
end)
c.MouseLeave:Connect(function()
tween(c, 0.35, { BackgroundColor3 = T.Card })
local on = c:GetAttribute("On") == true
tween(st, 0.35, { Color = on and T.GoldDark or T.Line, Transparency = on and 0.1 or 0.2 })
end)
end
local function card(parent, h)
local st = stroke(T.Line, 1, 0.2)
local c = new("Frame", { Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = T.Card, BorderSizePixel = 0, LayoutOrder = nextOrder() },
{ corner(12), st })
c.Parent = parent
FX.hoverCard(c, st)
return c
end
local function sectionLabel(parent, th, en)
local l = T2(new("TextLabel", {
Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, LayoutOrder = nextOrder(), Parent = parent,
TextColor3 = T.White, TextSize = SZ.section, Font = F_BLACK, TextXAlignment = Enum.TextXAlignment.Left,
}), "◆  " .. th, "◆  " .. en)
FX.gold(l, 0)
local ln = new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.new(0.45, 0, 0, 1),
BackgroundColor3 = T.Gold, BackgroundTransparency = 0.3, BorderSizePixel = 0 })
ln.Parent = l
new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) }) }).Parent = ln
end
local function textCard(parent, th, en, color)
local st = stroke(T.Line, 1, 0.2)
local c = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = T.Card,
BorderSizePixel = 0, LayoutOrder = nextOrder() }, { corner(12), st,
new("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }) })
c.Parent = parent
FX.hoverCard(c, st)
local l = new("TextLabel", {
Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, RichText = true,
TextColor3 = color or T.Gray, TextSize = SZ.body, Font = F_MED, TextWrapped = true, LineHeight = 1.15,
TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Parent = c,
})
if th then T2(l, th, en) end
return l
end
local Toast
local function notify(msg)
if Toast then Toast:Destroy() end
Toast = new("TextLabel", {
Size = UDim2.fromOffset(340, 40), Position = UDim2.new(0.5, -170, 1, 12), ZIndex = 60,
BackgroundColor3 = Color3.fromRGB(20, 17, 14), TextColor3 = T.GoldLight, Text = "◆  " .. msg, TextSize = 15, Font = F_BOLD,
}, { corner(12), stroke(T.Gold, 1.2, 0.1) })
Toast.Parent = Main
local t = Toast
do
local bar = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -3), Size = UDim2.new(1, -20, 0, 2),
BackgroundColor3 = T.Gold, BorderSizePixel = 0, ZIndex = 61 }, { corner(1) })
bar.Parent = t
FX.tw(bar, 2.3, { Size = UDim2.new(0, 0, 0, 2) }, Enum.EasingStyle.Linear)
end
FX.tw(t, 0.55, { Position = UDim2.new(0.5, -170, 1, -56) }, Enum.EasingStyle.Back)
task.delay(2.3, function()
if t and t.Parent then
FX.tw(t, 0.4, { Position = UDim2.new(0.5, -170, 1, 12), BackgroundTransparency = 1, TextTransparency = 1 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
task.wait(0.45)
if t then t:Destroy() end
end
end)
end
FX.notify = notify
local renders = {}
paintToggles = function() for _, f in ipairs(renders) do f() end end
local function cancelCut()
if Cutting then Cutting = false; task.spawn(call, RE.CancelCut) end
end
local function stopMode(key)
if hoverPos or key == "AutoCrab" or key == "AutoSpear" then task.spawn(goSafe) end
setRunSpeed(false)
if key == "AutoFish" then
if CurCast then task.spawn(call, RE.CancelCast) end
resetCast()
elseif key == "AutoSea" or key == "AutoDurian" then Cfg._VH.stop(); cancelCut()
elseif key == "AutoRubber" then cancelTap(); stopWalking()
elseif key == "AutoOrchard" or key == "AutoLatex" then cancelCut()
elseif key == "AutoCrab" then
if Pulling then task.spawn(call, RE.TrapCancelPull, Pulling); Pulling = nil end
end
end
local onToggle = {}
local function toggle(page, key, th, en, dth, den)
table.insert(Cfg._AI.KB.ctl, { kind = "toggle", page = page, key = key, th = th, en = en, dth = dth, den = den })
local c = card(page, 64)
T2(new("TextLabel", { Size = UDim2.new(1, -90, 0, 22), Position = UDim2.fromOffset(14, 9), BackgroundTransparency = 1, Parent = c,
TextColor3 = T.White, TextSize = SZ.title, Font = F_BOLD, TextXAlignment = Enum.TextXAlignment.Left }), th, en)
T2(new("TextLabel", { Size = UDim2.new(1, -90, 0, 20), Position = UDim2.fromOffset(14, 33), BackgroundTransparency = 1, Parent = c,
TextColor3 = T.Gray, TextSize = SZ.desc, Font = F_REG, TextXAlignment = Enum.TextXAlignment.Left,
TextTruncate = Enum.TextTruncate.AtEnd }), dth or "", den or dth or "")
local pill = new("TextButton", { Size = UDim2.fromOffset(52, 28), Position = UDim2.new(1, -66, 0.5, -14),
BackgroundColor3 = T.Line, Text = "", AutoButtonColor = false }, { corner(14) })
pill.Parent = c
local grad = FX.gold(pill, 0)
grad.Enabled = false
local glow = stroke(T.GoldLight, 1.5, 1)
glow.Parent = pill
local knob = new("Frame", { Size = UDim2.fromOffset(22, 22), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(14, 14),
BackgroundColor3 = T.Gray }, { corner(11) })
knob.Parent = pill
local cardStroke = c:FindFirstChildOfClass("UIStroke")
local first, lastOn = true, nil
local function render()
local on = Cfg[key] == true
if on == lastOn then return end
lastOn = on
c:SetAttribute("On", on)
grad.Enabled = on
tween(pill, 0.3, { BackgroundColor3 = on and T.White or T.Line })
tween(glow, 0.4, { Transparency = on and 0.2 or 1 })
if first then
knob.Position = UDim2.fromOffset(on and 38 or 14, 14)
knob.BackgroundColor3 = on and T.Bg or T.Gray
else
FX.tw(knob, 0.12, { Size = UDim2.fromOffset(30, 18) })
task.delay(0.12, function() FX.tw(knob, 0.35, { Size = UDim2.fromOffset(22, 22) }, Enum.EasingStyle.Back) end)
FX.tw(knob, 0.45, { Position = UDim2.fromOffset(on and 38 or 14, 14), BackgroundColor3 = on and T.Bg or T.Gray }, Enum.EasingStyle.Back)
end
if cardStroke and on then tween(cardStroke, 0.4, { Color = T.GoldDark, Transparency = 0.1 }) end
if cardStroke and not on then tween(cardStroke, 0.4, { Color = T.Line, Transparency = 0.2 }) end
first = false
end
FX.press(pill)
table.insert(renders, render)
pill.MouseButton1Click:Connect(function()
Cfg[key] = not Cfg[key]
if table.find(MAIN_MODES, key) then
if Cfg[key] then
for _, k in ipairs(MAIN_MODES) do if k ~= key and Cfg[k] then Cfg[k] = false; stopMode(k) end end
else
stopMode(key)
end
end
if onToggle[key] then pcall(onToggle[key], Cfg[key]) end
paintToggles()
notify(L(th, en) .. (Cfg[key] and "  ·  ON" or "  ·  OFF"))
end)
render()
end
local function slider(page, key, th, en, min, max, step, suffix, onChange)
table.insert(Cfg._AI.KB.ctl, { kind = "slider", page = page, key = key, th = th, en = en })
local c = card(page, 70)
T2(new("TextLabel", { Size = UDim2.new(0.68, 0, 0, 22), Position = UDim2.fromOffset(14, 9), BackgroundTransparency = 1, Parent = c,
TextColor3 = T.White, TextSize = SZ.title, Font = F_BOLD, TextXAlignment = Enum.TextXAlignment.Left }), th, en)
local val = new("TextLabel", { Size = UDim2.new(0.3, 0, 0, 22), Position = UDim2.new(0.7, -14, 0, 9), BackgroundTransparency = 1,
Text = "", TextColor3 = T.GoldLight, TextSize = SZ.title, Font = F_BLACK, TextXAlignment = Enum.TextXAlignment.Right })
val.Parent = c
local bar = new("Frame", { Size = UDim2.new(1, -28, 0, 8), Position = UDim2.fromOffset(14, 46), BackgroundColor3 = T.Line, BorderSizePixel = 0 }, { corner(4) })
bar.Parent = c
local fill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = T.White, BorderSizePixel = 0 }, { corner(4) })
fill.Parent = bar
FX.shimmer(fill, 2.8, 0)
local knob = new("Frame", { Size = UDim2.fromOffset(18, 18), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5),
BackgroundColor3 = T.GoldLight }, { corner(9), stroke(T.Bg, 2) })
knob.Parent = bar
local kglow = stroke(T.Gold, 3, 1)
kglow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
local kring = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1),
BackgroundTransparency = 1 }, { corner(12), kglow })
kring.Parent = knob
bar.MouseEnter:Connect(function() FX.tw(knob, 0.3, { Size = UDim2.fromOffset(22, 22) }, Enum.EasingStyle.Back); tween(kglow, 0.3, { Transparency = 0.4 }) end)
bar.MouseLeave:Connect(function() FX.tw(knob, 0.3, { Size = UDim2.fromOffset(18, 18) }); tween(kglow, 0.3, { Transparency = 1 }) end)
local function setRel(rel, silent)
rel = math.clamp(rel, 0, 1)
local v = math.clamp(min + math.floor(((max - min) * rel) / step + 0.5) * step, min, max)
if step < 1 then v = math.floor(v * 1000 + 0.5) / 1000 end
Cfg[key] = v
local r = (v - min) / (max - min)
fill.Size = UDim2.fromScale(r, 1)
knob.Position = UDim2.fromScale(r, 0.5)
val.Text = (step < 1 and string.format("%.2f", v) or tostring(math.floor(v))) .. (suffix or "")
if onChange and not silent then pcall(onChange, v) end
end
local function paintOnly()
local v = Cfg[key] or min
local r = math.clamp((v - min) / (max - min), 0, 1)
fill.Size = UDim2.fromScale(r, 1)
knob.Position = UDim2.fromScale(r, 0.5)
val.Text = (step < 1 and string.format("%.2f", v) or tostring(math.floor(v + 0.5))) .. (suffix or "")
end
paintOnly()
table.insert(renders, paintOnly)
local dragging = nil
bar.Active = true
local hit = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, 16, 0, 34),
BackgroundTransparency = 1, Active = true, ZIndex = 5 })
hit.Parent = bar
hit.InputBegan:Connect(function(i)
if dragging then return end
if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
dragging = i
page.ScrollingEnabled = false
setRel((i.Position.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X)
end
end)
track(UserInputService.InputChanged:Connect(function(i)
if FX.isDrag(i, dragging) then
setRel((i.Position.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X)
end
end))
track(UserInputService.InputEnded:Connect(function(i)
if dragging and FX.isDrag(i, dragging) then dragging = nil; page.ScrollingEnabled = true end
end))
end
local function actionButton(page, th, en, dth, den, lth, len, fn)
table.insert(Cfg._AI.KB.ctl, { kind = "action", page = page, th = th, en = en, dth = dth, den = den })
local c = card(page, 64)
T2(new("TextLabel", { Size = UDim2.new(1, -130, 0, 22), Position = UDim2.fromOffset(14, 9), BackgroundTransparency = 1, Parent = c,
TextColor3 = T.White, TextSize = SZ.title, Font = F_BOLD, TextXAlignment = Enum.TextXAlignment.Left }), th, en)
T2(new("TextLabel", { Size = UDim2.new(1, -130, 0, 20), Position = UDim2.fromOffset(14, 33), BackgroundTransparency = 1, Parent = c,
TextColor3 = T.Gray, TextSize = SZ.desc, Font = F_REG, TextXAlignment = Enum.TextXAlignment.Left,
TextTruncate = Enum.TextTruncate.AtEnd }), dth, den)
local b = new("TextButton", { Size = UDim2.fromOffset(100, 32), Position = UDim2.new(1, -114, 0.5, -16), BackgroundColor3 = T.White,
TextColor3 = Color3.fromRGB(30, 22, 10), TextSize = 14, Font = F_BLACK, AutoButtonColor = false }, { corner(8) })
T2(b, lth, len)
b.Parent = c
FX.shimmer(b, 2.2 + math.random() * 1.2)
FX.press(b)
FX.ripple(b, T.White)
local busy = false
b.MouseButton1Click:Connect(function()
if busy then return end
busy = true
tween(b, 0.15, { BackgroundColor3 = T.Dim })
task.spawn(function()
local ok, err = pcall(fn)
if not ok then notify("error: " .. tostring(err):sub(1, 40)) end
busy = false
if b.Parent then tween(b, 0.25, { BackgroundColor3 = T.White }) end
end)
end)
end
local function selector(page, key, th, en, options, onChange)
table.insert(Cfg._AI.KB.ctl, { kind = "selector", page = page, key = key, th = th, en = en })
local c = card(page, 64)
T2(new("TextLabel", { Size = UDim2.new(1, -200, 0, 22), Position = UDim2.fromOffset(14, 21), BackgroundTransparency = 1, Parent = c,
TextColor3 = T.White, TextSize = SZ.title, Font = F_BOLD, TextXAlignment = Enum.TextXAlignment.Left }), th, en)
local b = new("TextButton", { Size = UDim2.fromOffset(170, 32), Position = UDim2.new(1, -184, 0.5, -16), BackgroundColor3 = T.GoldBg,
Text = "", TextColor3 = T.GoldLight, TextSize = 14, Font = F_BOLD, AutoButtonColor = false }, { corner(8), stroke(T.Gold, 1, 0.35) })
b.Parent = c
FX.press(b)
FX.ripple(b)
b.MouseButton1Click:Connect(function()
b.TextTransparency = 0.7
FX.tw(b, 0.35, { TextTransparency = 0 })
end)
local function paint() b.Text = "◀  " .. tostring(options[Cfg[key]] or "-") .. "  ▶" end
table.insert(renders, paint)
paint()
b.MouseButton1Click:Connect(function() Cfg[key] = Cfg[key] % #options + 1; paint(); if onChange then pcall(onChange, Cfg[key]) end end)
b.MouseButton2Click:Connect(function() Cfg[key] = (Cfg[key] - 2) % #options + 1; paint(); if onChange then pcall(onChange, Cfg[key]) end end)
end
local Lighting = game:GetService("Lighting")
local saved = { props = {}, inst = {} }
local fxConn = nil
local function saveSet(obj, prop, value)
saved.inst[obj] = saved.inst[obj] or {}
if saved.inst[obj][prop] == nil then
local ok, cur = pcall(function() return obj[prop] end)
if ok then saved.inst[obj][prop] = cur end
end
pcall(function() obj[prop] = value end)
end
local function restoreProp(prop, classCheck)
for obj, props in pairs(saved.inst) do
if props[prop] ~= nil and (not classCheck or classCheck(obj)) then
pcall(function() obj[prop] = props[prop] end)
props[prop] = nil
end
end
end
local function isFx(o) return o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Beam") or o:IsA("Smoke") or o:IsA("Fire") or o:IsA("Sparkles") end
local function applyObj(o)
if Cfg.NoParticles and isFx(o) then saveSet(o, "Enabled", false) end
if Cfg.NoTextures and (o:IsA("Decal") or o:IsA("Texture")) then saveSet(o, "Transparency", 1) end
local c = char()
if Cfg.LowMaterial and o:IsA("BasePart") and not (c and o:IsDescendantOf(c)) then
saveSet(o, "Material", Enum.Material.SmoothPlastic)
saveSet(o, "Reflectance", 0)
end
end
local function sweepWorld()
if not (Cfg.NoParticles or Cfg.NoTextures or Cfg.LowMaterial) then return end
task.spawn(function()
local list = workspace:GetDescendants()
for i, o in ipairs(list) do
if not Alive then return end
applyObj(o)
if i % 2000 == 0 then task.wait() end
end
end)
end
local function ensureFxConn()
local need = Cfg.NoParticles or Cfg.NoTextures or Cfg.LowMaterial
if need and not fxConn then
fxConn = workspace.DescendantAdded:Connect(function(o) task.defer(applyObj, o) end)
elseif not need and fxConn then
fxConn:Disconnect(); fxConn = nil
end
end
local Perf = {}
function Perf.LowGfx(on)
pcall(function()
local r = settings().Rendering
if on then saveSet(r, "QualityLevel", Enum.QualityLevel.Level01) else restoreProp("QualityLevel") end
end)
end
function Perf.NoShadow(on)
if on then saveSet(Lighting, "GlobalShadows", false); saveSet(Lighting, "ShadowSoftness", 0)
else restoreProp("GlobalShadows"); restoreProp("ShadowSoftness") end
end
function Perf.NoEffects(on)
if on then
saveSet(Lighting, "FogEnd", 1e9)
for _, e in ipairs(Lighting:GetDescendants()) do
if e:IsA("PostEffect") then saveSet(e, "Enabled", false)
elseif e:IsA("Atmosphere") then saveSet(e, "Density", 0); saveSet(e, "Haze", 0); saveSet(e, "Glare", 0) end
end
else
restoreProp("FogEnd"); restoreProp("Density"); restoreProp("Haze"); restoreProp("Glare")
restoreProp("Enabled", function(o) return o:IsA("PostEffect") end)
end
end
function Perf.NoParticles(on)
if on then sweepWorld() else restoreProp("Enabled", isFx) end
ensureFxConn()
end
function Perf.NoTextures(on)
if on then sweepWorld() else restoreProp("Transparency", function(o) return o:IsA("Decal") or o:IsA("Texture") end) end
ensureFxConn()
end
function Perf.LowMaterial(on)
if on then sweepWorld() else restoreProp("Material"); restoreProp("Reflectance") end
ensureFxConn()
end
function Perf.LowWater(on)
local t = workspace:FindFirstChildOfClass("Terrain")
if not t then return end
if on then
saveSet(t, "WaterWaveSize", 0); saveSet(t, "WaterWaveSpeed", 0); saveSet(t, "WaterReflectance", 0); saveSet(t, "Decoration", false)
else
restoreProp("WaterWaveSize"); restoreProp("WaterWaveSpeed"); restoreProp("WaterReflectance"); restoreProp("Decoration")
end
end
function Perf.No3D(on) pcall(function() RunService:Set3dRenderingEnabled(not on) end) end
local function applyFpsCap(v)
local f = setfpscap or (syn and syn.setfpscap)
if f then pcall(f, v >= 240 and 0 or v); Cfg._fpsSet = true
else notify(L("executor นี้ไม่รองรับ setfpscap", "Executor has no setfpscap")) end
end
for k, fn in pairs(Perf) do onToggle[k] = fn end
local function restoreAllPerf()
for k, fn in pairs(Perf) do if Cfg[k] then Cfg[k] = false; pcall(fn, false) end end
if fxConn then fxConn:Disconnect(); fxConn = nil end
pcall(function() RunService:Set3dRenderingEnabled(true) end)
if Cfg._fpsSet then
local f = setfpscap or (syn and syn.setfpscap)
if f then pcall(f, 60) end
Cfg._fpsSet = false
Cfg.FpsCap = 60
end
end
local P_Home   = createTab("home",   "🏠",  "หน้าหลัก",     "Home")
local openBook
local P_Fish   = createTab("fish",   "🎣", "ตกปลา",       "Fishing")
local P_Crab   = createTab("crab",   "🦀", "ไซปู",         "Crab Trap")
local P_Orch   = createTab("orch",   "🍈", "สวนผลไม้",     "Orchard")
local P_Rubber = createTab("rubber", "🌳", "กรีดยาง",      "Rubber")
local P_Spear  = createTab("spear",  "🔱", "ยิงฉมวก",      "Spear")
local P_Raft   = createTab("raft",   "🌱", "แพ & สวนผัก",  "Raft & Garden")
local P_Reward = createTab("reward", "🎁", "รางวัล",       "Rewards")
local P_Set    = createTab("set",    "⚙",  "ตั้งค่า",       "Settings")
FX.P_Contact = createTab("contact", "💬", "ติดต่อเจ้าของ", "Contact Owner")
sideButton("📖", "คู่มือ (เปิดสมุด)", "Guide Book", function() if openBook then openBook() end end)
sectionLabel(P_Home, "สถานะสด", "LIVE STATUS")
local status = card(P_Home, 116)
T2(new("TextLabel", { Size = UDim2.new(1, -28, 0, 18), Position = UDim2.fromOffset(14, 10), BackgroundTransparency = 1, Parent = status,
TextColor3 = T.Dim, TextSize = SZ.section, Font = F_BOLD, TextXAlignment = Enum.TextXAlignment.Left }), "ถังปลา", "FISH BUCKET")
local FishCount = new("TextLabel", { Size = UDim2.new(0.5, 0, 0, 34), Position = UDim2.fromOffset(14, 28), BackgroundTransparency = 1,
Text = "- / -", TextColor3 = T.White, TextSize = 28, Font = F_BLACK, TextXAlignment = Enum.TextXAlignment.Left })
FishCount.Parent = status
local MoneyLbl = new("TextLabel", { Size = UDim2.new(0.5, -28, 0, 34), Position = UDim2.new(0.5, 0, 0, 28), BackgroundTransparency = 1,
Text = "฿0", TextColor3 = T.White, TextSize = 24, Font = F_BLACK, TextXAlignment = Enum.TextXAlignment.Right })
MoneyLbl.Parent = status
FX.shimmer(MoneyLbl, 3.2)
FX.moneyScale = new("UIScale", { Scale = 1 })
FX.moneyScale.Parent = MoneyLbl
local ProgBg = new("Frame", { Size = UDim2.new(1, -28, 0, 8), Position = UDim2.fromOffset(14, 68), BackgroundColor3 = T.Line, BorderSizePixel = 0 }, { corner(4) })
ProgBg.Parent = status
local ProgFill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = T.White, BorderSizePixel = 0 }, { corner(4) })
ProgFill.Parent = ProgBg
FX.shimmer(ProgFill, 2, 0)
local StatusLine = new("TextLabel", { Size = UDim2.new(1, -28, 0, 30), Position = UDim2.fromOffset(14, 82), BackgroundTransparency = 1,
Text = "", TextColor3 = T.White, TextSize = SZ.body, Font = F_MED, TextWrapped = true,
TextTruncate = Enum.TextTruncate.AtEnd,
TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top })
StatusLine.Parent = status
sectionLabel(P_Home, "สถิติ", "STATS")
local StatsText = textCard(P_Home, nil, nil, T.White)
sectionLabel(P_Home, "เริ่มใช้งานเร็ว", "QUICK START")
textCard(P_Home,
"1) เลือกแท็บโหมดที่ต้องการทางซ้าย แล้วเปิดสวิตช์หลัก\n2) โหมดหลักเปิดได้ทีละอย่าง (เปิดอันใหม่ อันเก่าปิดเอง)\n3) งานเสริมในแท็บ แพ & สวนผัก / รางวัล เปิดพร้อมกันได้\n4) อ่านรายละเอียดแต่ละฟังก์ชันในแท็บ 📖 คู่มือ",
"1) Pick a mode tab on the left and turn on its main switch\n2) Only one main mode runs at a time (turning one on turns the other off)\n3) Side tasks in Raft & Garden / Rewards can run together\n4) Read the 📖 Guide tab for every feature")
local GUIDE = {
{ "🤖 AI ผู้ช่วย", "🤖 AI Helper",
"• กดปุ่มลอย 🤖 หรือปุ่ม 🤖 บนแถบบน เพื่อเปิดหน้าต่าง AI\n• เลือกอาการ เช่น ไม่ขายปลา ไม่เติมน้ำมัน เดินติด หรือพิมพ์บอกเอง\n• AI จะดูค่าที่ตั้งกับสถานะจริง แล้วบอกสาเหตุ วิธีแก้ และมีปุ่มแก้ให้\n• จุดแดงบน 🤖 = พบปัญหา แตะดูได้เลย\n• ข้อที่แก้เองไม่ได้ กดส่งรายงาน แล้ววางใน Discord ให้ผู้พัฒนา (ไม่มีชื่อผู้เล่นในรายงาน)",
"• Tap the floating 🤖 or the 🤖 button on the top bar\n• Pick a symptom or type it\n• It checks your real settings and status, explains the cause and offers a fix button\n• A red dot on 🤖 means it found a problem\n• If you can't fix it, copy the report and paste it in Discord (no player name inside)" },
{ "🚀 เริ่มต้น", "🚀 Getting started",
"• รันสคริปต์ หน้าต่างจะเด้งขึ้นกลางจอ\n• ลากแถบด้านบนเพื่อย้ายหน้าต่าง · ปุ่ม — ย่อ · ปุ่ม X ปิดสคริปต์และหยุดทุกอย่างทันที\n• ปุ่ม TH/EN มุมขวาบน = สลับภาษา · กด RightShift = ซ่อน/แสดงหน้าต่าง\n• มือถือ: หน้าต่างย่อให้พอดีจอเอง · กด — จะเหลือปุ่มกลม แตะเพื่อเปิดกลับ ลากย้ายได้\n• หน้าหลักแสดงสถานะตอนนี้ เงิน ปลาในถัง และสถิติทั้งหมด",
"• Run the script and the window appears in the middle\n• Drag the top bar to move · — minimizes · X closes the script and stops everything\n• TH/EN button (top right) switches language · RightShift hides/shows the window\n• Phone: the window fits your screen · — shrinks it to a round button, tap to reopen, drag to move\n• Home shows current status, money, bucket and all stats" },
{ "🎣 ตกปลา", "🎣 Fishing",
"• ยืนริมน้ำ หันกล้องไปทางน้ำ แล้วเปิด Auto Farm Fish (ต้องมีเบ็ดใน Backpack)\n• สคริปต์เหวี่ยง → รอปลากิน → ตวัด → คำนวณมินิเกมให้ชนะ แล้วส่งผลให้เซิร์ฟเวอร์\n• Auto Bucket: ใส่ปลาลงถังเอง · Release Big Fish: ปล่อยปลาตัวใหญ่ที่ใส่ถังไม่ได้\n• Keep Illegal: เก็บปลาผิดกฎหมาย (ปิด = ปล่อยคืน ปลอดภัยกว่า)\n• Auto Sell: เมื่อถังเต็ม (หรือครบ N ตัว) จะเดินทางไปแม่ค้าปลา ขาย แล้วกลับจุดเดิม\n• แรงเหวี่ยง 1.00 = ไกลสุด\n• เบ็ดที่ใช้ตกปลา: รายการแสดงเฉพาะเบ็ดที่มีในกระเป๋า กดเลือกคันที่ต้องการ (ค่าเริ่ม = ดีที่สุดอัตโนมัติ) · บอก Lv / แรง / โอกาส Epic-Legend\n• ซื้อเบ็ดที่ดีกว่าอัตโนมัติ: ตอนไปขายปลา ถ้าเงินพอ (หักเงินที่ตั้งให้เก็บไว้) จะซื้อเบ็ดระดับสูงสุดที่ซื้อได้จากแม่ค้าปลา · ปิดไว้เป็นค่าเริ่ม\n• เก็บปลาหายากทันที: ปลา Epic/Legend ไม่ต้องรอการ์ดโชว์ ตกต่อได้เลย\n• การตั้งค่าบันทึกอัตโนมัติ (ยกเว้นปุ่มเปิดฟาร์ม) · ล้างได้ในหน้าตั้งค่า",
"• Stand by water, face the camera at the water, turn on Auto Farm Fish (rod required)\n• Cast → wait for bite → hook → the minigame is solved and sent to the server\n• Auto Bucket stores fish · Release Big Fish frees fish that can't go in the bucket\n• Keep Illegal keeps illegal fish (off = release, safer)\n• Auto Sell travels to the fish market when the bucket is full (or every N fish) and comes back\n• Cast power 1.00 = farthest\n• Rod to Use: the list shows only rods in your backpack, tap one to use it (default = best, automatic) · shows Lv / power / Epic-Legend odds\n• Auto Buy Better Rod: on sell trips, buys the best rod you can afford (after the amount you set to keep) from the fish market · off by default\n• Instant Keep Great Catch: Epic/Legend fish skip the showcase card\n• Settings save automatically (farm switches excluded) · reset in Settings" },
{ "🚤 ออกเรือตกทะเล", "🚤 Sea Farm",
"• เปิด \"ออกเรือตกปลาอัตโนมัติ\" ในแท็บตกปลา แล้วปล่อยได้เลย: เรียกเรือ → ขึ้นเรือ → ขับออกทะเล → ลงมายืนตกบนเรือ → ลังเรือกับถังเต็ม → ขับกลับมาจอดท่าตลาด → ยกลังขาย → ออกเรือใหม่\n• จุดตกปลา: เรือ Lv1 แนะนำเกาะตาปูน (ไกลกว่าแต่ปลาแพงกว่า) · อัตโนมัติ = เรือ Lv1 เกาะหิน · Lv2 ทะเลลึก · Lv3 ทะเลลึกไกล\n• เรือวิ่งด้วยระบบขับของเกม ไม่ใช่วาร์ป\n• เติมน้ำมันเอง: น้ำมันต่ำกว่า 60% จะจอดฝั่งปั๊มตอนกลับมาขาย ต่ำกว่า 25% จะกลับไปเติมทันที\n• ปลาที่ไม่มีที่เก็บจะถูกปล่อย เพราะเกมไม่ให้ขับเรือขณะถือปลา\n• ระหว่างโหมดนี้ งานเสริมที่ต้องเดิน (สวนผัก/กระชัง) จะพักไว้",
"• Turn on \"Auto Sea Fishing\" in the Fishing tab and leave it: calls the boat → boards → sails out → fishes from the deck → crate and bucket full → docks at the market → sells → sails again\n• Spot: Auto = Lv1 Rock Island · Lv2 Deep Sea · Lv3 Far Deep\n• The boat uses the game's own driving, not teleports\n• Auto refuel: below 60% it docks on the pump side when coming back to sell\n• Fish with nowhere to go are released, the game blocks driving while holding fish\n• Side tasks that need walking (garden/cage) pause in this mode" },
{ "🛵 ขโมยทุเรียนด้วยรถ", "🛵 Durian Run",
"• ต้องมีไม้สอย (Pole) · เปิด \"ขโมยทุเรียนอัตโนมัติ (ขี่รถ)\" ในแท็บสวนผลไม้\n• เรียกรถพ่วงที่แพ → ขี่เข้าสวนทางประตู → สอย → ใส่ตะกร้ารถ (6 ลูก) → ขับไปโรงรับซื้อ → ขาย → วนใหม่\n• คนสวน/ตำรวจเข้าใกล้หรือโดนตี: ขึ้นรถขับหนีออกประตูที่ไกลจากคนสวน แล้วค่อยกลับมา\n• เลือกประเภทได้: ทั้งหมด / กลายพันธุ์ / ใหญ่ / กลาง / เล็ก\n• โควตาเต็มแล้วราคาจะลดมาก เปิด \"หยุดเมื่อโควตาหมด\" ได้ถ้าไม่อยากเสี่ยงต่อ\n• ยังเสี่ยงติดดาว/โดนจับได้ตามปกติของเกม",
"• Needs a Pole · turn on \"Auto Durian Run\" in the Orchard tab\n• Calls the sidecar at your raft → enters through the gate → cuts → loads the basket (6) → drives to the buyer → sells → repeats\n• Owner/police too close or you get hit: mounts and drives out the gate farthest from the owner, then returns\n• Choose type: all / mutant / large / medium / small\n• After the quota the price drops a lot; use \"Stop When Quota Is Used Up\" to stop there\n• You can still get stars or be arrested, as in normal play" },
{ "🦀 ไซปู", "🦀 Crab Trap",
"• วางไซลงน้ำเองครั้งแรก (ซื้อไซที่แม่ค้าปลา → หยิบจากชั้น → วาง)\n• เปิด Auto Crab Trap: สคริปต์ไปกู้ไซที่มีปูถึงจำนวนที่ตั้ง → ใส่เหยื่อวางซ้ำที่เดิม\n• Sell Bag At: ขายปูเมื่อกระเป๋าเต็มถึง % ที่ตั้ง · Auto Buy Bait: ซื้อเหยื่อตอนไปขาย\n• ปิด Re-bait = พับไซเก็บหลังกู้",
"• Place your traps in the water manually the first time\n• Auto Crab Trap pulls traps that reached the item count, re-baits and drops them again\n• Sell Bag At sells crabs when the bag reaches that % · Auto Buy Bait restocks bait\n• Re-bait off = fold the trap after pulling" },
{ "🍈 สวนผลไม้ / น้ำยาง", "🍈 Orchard / Latex",
"• ต้องมี Durian Pole ใน Backpack · เลือกชนิด: ทุเรียน ปาล์ม สะตอ มะพร้าว(พื้น)\n• ไปที่ต้น → สอย → เก็บผลที่ตก → ไปขายที่พ่อค้า\n• กันโดนดึงกลับ: เข้า-ออกสวนทางประตูเท่านั้น (ไม่ข้ามรั้ว) · หลบเจ้าของสวน: เช็คระยะมอง (กลางวัน 60 / กลางคืน 35) + มุมมอง 110° + สิ่งบัง · ไม่สอยลูกที่เจ้าของเห็น · ถ้าเจ้าของเห็นระหว่างเดิน/สอย จะหยุดทันทีแล้ววิ่งออกประตูที่ไกลจากเจ้าของ · ติดดาว = หยุดขโมยจนกว่าจะหาย · แนะนำเปิด 'ขโมยเฉพาะกลางคืน'\n• ถ้ายังโดนดึง หน้าหลักจะขึ้น 'ถูกเกมดึงกลับ X studs (สาเหตุ)' ส่งข้อความนั้นมาได้\n• Auto Latex: ต้องมีกระป๋องยาง (Rubber Can) จะเก็บถ้วยน้ำยางที่เต็ม แล้วไปขาย",
"• Needs a Durian Pole · choose Durian, Palm, Sator, ground Coconut\n• Goes to the tree → cuts → picks up → sells to the buyer\n• Anti pull-back: enters/leaves orchards only through gates (never over fences) · owner avoidance checks sight range (60 day / 35 night) + 110° FOV + cover · skips fruit the owner can see · if seen while walking/cutting it stops at once and runs out the gate farthest from the owner · wanted = stop stealing until it clears · 'Steal at Night Only' recommended\n• If still pulled back, Home shows 'Pulled back by the game X studs (reason)' — send that text\n• Auto Latex needs a Rubber Can; collects full latex cups then sells" },
{ "🌳 กรีดยาง", "🌳 Rubber Job",
"• เปิด Auto Rubber Job: สคริปต์ไปสมัครงานที่โต๊ะ (ถ้า executor มี fireproximityprompt) แล้วเดินไปกรีดทีละต้น\n• ทางมีดและเวลากรีดสุ่มให้เหมือนคน ไม่วาร์ประหว่างต้น\n• ระหว่างเข้ากะ เกมไม่ให้ตกปลา/ขายของ (JobLock) · ควรพักบ้าง อย่าทำติดกันหลายกะ",
"• Auto Rubber Job signs up at the desk (if your executor has fireproximityprompt) then walks tree to tree\n• Knife path and timing are randomized like a human; no teleporting between trees\n• While on shift the game blocks fishing/selling (JobLock) · take breaks between shifts" },
{ "🔱 ยิงฉมวก", "🔱 Spearfishing",
"• ต้องมีปืนฉมวก (SpearGear) · จุดดำน้ำอยู่ที่ RockIsland\n• สคริปต์ดำลงไปลอยตัวใต้น้ำ เล็งด้วยสูตรของเกมเอง ยิงเฉพาะเมื่อคำนวณว่าโดน\n• ปลาที่ได้ใช้ Auto Bucket / Auto Sell ของหน้าตกปลา",
"• Needs a spear gun (SpearGear) · the dive spot is RockIsland\n• Hovers underwater, aims with the game's own formula and only fires on a computed hit\n• Caught fish use Auto Bucket / Auto Sell from the Fishing tab" },
{ "🌱 แพ & สวนผัก", "🌱 Raft & Garden",
"• Auto Garden: ทุก 90 วิ ไปเก็บผักที่สุก ถอนต้นแก่ ปลูกเมล็ดที่เลือก (ซื้อเพิ่มได้) และไปขายผัก\n• Auto Feed Cages: ให้อาหารกระชังที่มีปลา (ซื้อ feed_bag เองเมื่อหมด)\n• Auto Upgrade Raft: อัปเกรดแพเมื่อเงินพอ\n• งานเหล่านี้ทำแทรกระหว่างโหมดหลัก เสร็จแล้วกลับจุดเดิม",
"• Auto Garden every 90 s: harvest ripe crops, uproot old ones, plant the chosen seed (can buy) and sell\n• Auto Feed Cages feeds cages with fish (buys feed_bag when empty)\n• Auto Upgrade Raft upgrades when you can afford it\n• These run between main-mode cycles and return you to where you were" },
{ "🎁 รางวัล / จุติ", "🎁 Rewards / Rebirth",
"• Auto Claim All ทุก 2 นาที: รางวัลรายวัน, เวลาเล่น, กลุ่ม, เควส (รวมโบนัส/รายสัปดาห์), จดหมาย, สมุดปลา\n• Auto Rebirth: จุติเมื่อพร้อม ⚠ ของที่ยังไม่ขายจะหาย ควรขายให้หมดก่อน",
"• Auto Claim All every 2 min: daily, playtime, group, quests (bonus/weekly), mail, fish book\n• Auto Rebirth rebirths when ready ⚠ unsold items are lost, sell first" },
{ "⚙ ตั้งค่า / ลดแลค", "⚙ Settings / Performance",
"• ภาษา TH/EN · ขนาด UI · วิธีเดินทาง (วาร์ป/วิ่งเร็ว/บินนุ่ม) · ความเร็ววิ่ง · กันจมน้ำ\n• ทะลุสิ่งกีดขวาง: เฉพาะตอนสคริปต์พาเดิน (ค่าเริ่ม) หรือทะลุตลอดเวลา · ไม่ติดรั้ว/ต้นไม้/บ้าน\n• ลดกราฟิก, ปิดเงา, ปิดหมอก/เอฟเฟกต์, ปิดอนุภาค, ปิดลายพื้นผิว, วัสดุเรียบ, น้ำนิ่ง\n• FPS Cap (ต้องมี setfpscap) · ปิดการเรนเดอร์ 3D = จอขาว ใช้ทรัพยากรน้อยสุดตอน AFK\n• ปิดสวิตช์ = คืนค่าเดิม · กด X จะคืนค่ากราฟิกทั้งหมด\n• Server Hop: ย้ายเซิร์ฟที่คนน้อย · Anti-AFK กันโดนเตะ",
"• Language TH/EN · UI scale · movement mode (teleport/run/fly) · run speed · anti-drown\n• Ghost walk: only while the script walks (default) or always · no snagging on fences/trees/houses\n• Low graphics, no shadows, no fog/effects, no particles, no textures, smooth materials, calm water\n• FPS cap (needs setfpscap) · Disable 3D = blank screen, lowest usage while AFK\n• Turning a switch off restores it · X restores all graphics\n• Server Hop moves to a quieter server · Anti-AFK prevents idle kicks" },
{ "⚠ ความปลอดภัย", "⚠ Safety",
"• เลือกวิธีเดินทางในหน้าตั้งค่า: วาร์ปทีละช่วง (ค่าเริ่ม) / วิ่งเร็ว / บินนุ่ม · เกมดึงกลับถ้าขยับเกิน 68 studs ต่อ 0.25 วิ จึงวาร์ปเป็นช่วงสั้น ๆ · หลังเดินทางไกลจะรอ 3 วิ ก่อนทำงาน\n• กันจมน้ำ: ถ้าตัวละครว่ายน้ำ จะพากลับจุดปลอดภัยล่าสุด · ไซปู/ฉมวกจบงานแล้วกลับขึ้นบก\n• ไซปู/ฉมวกใช้การลอยตัว ถ้าเกมเปิดตรวจการบินจะเสี่ยง\n• เกมให้คะแนนบอทจากการเล่นต่อเนื่องนาน >6 ชม. · ควรพักเป็นระยะ\n• การใช้สคริปต์ผิดกฎ Roblox อาจโดนแบน ใช้บัญชีรอง",
"• Pick a movement mode in Settings: Step teleport (default) / Run fast / Smooth fly · the game pulls you back if you move over 68 studs per 0.25 s, so teleports go in short hops · 3 s wait after long trips\n• Anti-Drown returns you to the last safe spot if you start swimming · Crab/Spear go back to land when done\n• Crab/Spear use hovering; risky if the game enables fly checks\n• The game scores bot-like play over 6 h without breaks · take breaks\n• Scripts break Roblox rules and may get you banned; use an alt" },
}
local BookAPI = {}
do
local PAPER, PAPER2 = Color3.fromRGB(247, 240, 222), Color3.fromRGB(238, 228, 206)
local INK, INK2 = Color3.fromRGB(48, 36, 24), Color3.fromRGB(125, 98, 70)
local LEATHER, GOLD = Color3.fromRGB(104, 60, 32), Color3.fromRGB(232, 190, 110)
local BW, BH = 660, 410
local HALF = BW / 2
local function tw(o, t, props, style, dir)
local tt = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.InOut), props)
tt:Play()
return tt
end
local Overlay = new("TextButton", { Size = UDim2.new(1, 0, 1, -55), Position = UDim2.fromOffset(0, 55), BackgroundColor3 = Color3.new(0, 0, 0),
BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Visible = false, ZIndex = 30 })
Overlay.Parent = Main
local BookF = new("Frame", { Size = UDim2.fromOffset(BW, BH), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
BackgroundTransparency = 1, ZIndex = 31 })
BookF.Parent = Overlay
local BookScale = new("UIScale", { Scale = 0.6 })
BookScale.Parent = BookF
new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 6, 0.5, 8), Size = UDim2.fromOffset(BW + 16, BH + 16),
BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.55, ZIndex = 31, Parent = BookF }, { corner(14) })
local function makePage(anchorX, color)
local p = new("Frame", { AnchorPoint = Vector2.new(anchorX, 0), Position = UDim2.fromOffset(HALF, 0), Size = UDim2.fromOffset(HALF, BH),
BackgroundColor3 = color, BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 32 }, { corner(10) })
p.Parent = BookF
local g = new("Frame", { Size = UDim2.new(0, 26, 1, 0), Position = anchorX == 1 and UDim2.new(1, -26, 0, 0) or UDim2.fromOffset(0, 0),
BackgroundColor3 = Color3.fromRGB(150, 125, 90), BorderSizePixel = 0, ZIndex = 33, Parent = p })
new("UIGradient", { Rotation = anchorX == 1 and 0 or 180, Transparency = NumberSequence.new(1, 0.55) }).Parent = g
local inner = new("Frame", { AnchorPoint = Vector2.new(anchorX, 0), Position = UDim2.fromScale(anchorX, 0), Size = UDim2.fromOffset(HALF, BH),
BackgroundTransparency = 1, ZIndex = 34 })
inner.Parent = p
return p, inner
end
local LeftPage, LeftIn = makePage(1, PAPER2)
local RightPage, RightIn = makePage(0, PAPER)
new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(HALF, 0), Size = UDim2.fromOffset(4, BH),
BackgroundColor3 = Color3.fromRGB(175, 155, 120), BorderSizePixel = 0, ZIndex = 37, Parent = BookF })
local function lbl(parent, props)
local o = new("TextLabel", { BackgroundTransparency = 1, TextColor3 = INK, Font = F_MED, TextSize = 15, ZIndex = 35,
TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true })
for k, v in pairs(props) do o[k] = v end
o.Parent = parent
return o
end
local LTitle = lbl(LeftIn, { Position = UDim2.fromOffset(26, 20), Size = UDim2.new(1, -52, 0, 28), Font = F_BLACK, TextSize = 22 })
local LSub = lbl(LeftIn, { Position = UDim2.fromOffset(26, 52), Size = UDim2.new(1, -52, 0, 20), TextColor3 = INK2, Font = F_BOLD, TextSize = 14 })
new("Frame", { Position = UDim2.fromOffset(26, 76), Size = UDim2.new(1, -52, 0, 1), BackgroundColor3 = INK2, BackgroundTransparency = 0.5,
BorderSizePixel = 0, ZIndex = 35, Parent = LeftIn })
local TocList = new("Frame", { Position = UDim2.fromOffset(20, 84), Size = UDim2.new(1, -40, 1, -130), BackgroundTransparency = 1, ZIndex = 35 })
TocList.Parent = LeftIn
new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }).Parent = TocList
local LFoot = lbl(LeftIn, { Position = UDim2.new(0, 26, 1, -34), Size = UDim2.new(1, -52, 0, 20), TextColor3 = INK2, TextSize = 13 })
local RTitle = lbl(RightIn, { Position = UDim2.fromOffset(26, 20), Size = UDim2.new(1, -70, 0, 28), Font = F_BLACK, TextSize = 20 })
new("Frame", { Position = UDim2.fromOffset(26, 54), Size = UDim2.new(1, -52, 0, 1), BackgroundColor3 = INK2, BackgroundTransparency = 0.5,
BorderSizePixel = 0, ZIndex = 35, Parent = RightIn })
local RScroll = new("ScrollingFrame", { Position = UDim2.fromOffset(22, 62), Size = UDim2.new(1, -40, 1, -118), BackgroundTransparency = 1,
BorderSizePixel = 0, ScrollBarThickness = 3, ScrollBarImageColor3 = INK2, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 35 })
RScroll.Parent = RightIn
local RBody = lbl(RScroll, { Position = UDim2.fromOffset(4, 0), Size = UDim2.new(1, -12, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, TextSize = 15, LineHeight = 1.25 })
local function navBtn(txt, pos)
local b = new("TextButton", { AnchorPoint = Vector2.new(0.5, 0.5), Position = pos, Size = UDim2.fromOffset(40, 30), BackgroundColor3 = INK,
Text = txt, TextColor3 = PAPER, TextSize = 16, Font = F_BOLD, AutoButtonColor = true, ZIndex = 36 }, { corner(8) })
b.Parent = RightIn
return b
end
local PrevB = navBtn("◀", UDim2.new(0, 56, 1, -28))
local NextB = navBtn("▶", UDim2.new(1, -56, 1, -28))
local PageNo = lbl(RightIn, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, -28), Size = UDim2.fromOffset(120, 22),
TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, TextColor3 = INK2, Font = F_BOLD, TextSize = 14 })
local CloseB = new("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 16), Size = UDim2.fromOffset(32, 32),
BackgroundColor3 = Color3.fromRGB(150, 60, 50), Text = "X", TextColor3 = PAPER, TextSize = 15, Font = F_BOLD, ZIndex = 36 }, { corner(8) })
CloseB.Parent = RightIn
local Cover = new("Frame", { AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromOffset(HALF, 0), Size = UDim2.fromOffset(HALF, BH),
BackgroundColor3 = LEATHER, BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 40 }, { corner(10), stroke(GOLD, 2, 0.2) })
Cover.Parent = BookF
new("UIGradient", { Rotation = 0, Color = ColorSequence.new(Color3.fromRGB(80, 45, 22), Color3.fromRGB(125, 75, 40)) }).Parent = Cover
local CoverIn = new("Frame", { Size = UDim2.fromOffset(HALF, BH), BackgroundTransparency = 1, ZIndex = 41 })
CoverIn.Parent = Cover
new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -40, 1, -40),
BackgroundTransparency = 1, ZIndex = 41, Parent = CoverIn }, { corner(8), stroke(GOLD, 1.5, 0.35) })
local CoverIcon = lbl(CoverIn, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 96), Size = UDim2.fromOffset(200, 70),
Text = "📖", TextSize = 60, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 42 })
local CoverTitle = lbl(CoverIn, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 180), Size = UDim2.fromOffset(260, 80),
TextColor3 = GOLD, Font = F_BLACK, TextSize = 26, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 42 })
local CoverSub = lbl(CoverIn, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 268), Size = UDim2.fromOffset(260, 40),
TextColor3 = Color3.fromRGB(220, 190, 150), Font = F_BOLD, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 42 })
local _ = CoverIcon
local cur, busy, isOpen = 1, false, false
local tocBtns = {}
for i, g in ipairs(GUIDE) do
local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = INK, BackgroundTransparency = 1, Text = "",
TextColor3 = INK, TextSize = 15, Font = F_MED, TextXAlignment = Enum.TextXAlignment.Left, AutoButtonColor = false,
LayoutOrder = i, ZIndex = 36 }, { corner(6) })
b.Parent = TocList
tocBtns[i] = b
b.MouseButton1Click:Connect(function() if BookAPI.go then BookAPI.go(i) end end)
local _ = g
end
local function render()
local g = GUIDE[cur]
LTitle.Text = L("คู่มือ shawtyX", "shawtyX Guide")
LSub.Text = L("สารบัญ  ·  แตะบทเพื่อเปิด", "Contents  ·  tap a chapter")
LFoot.Text = L("RightShift = ซ่อน/แสดง  ·  X = ปิดสคริปต์", "RightShift = hide/show  ·  X = stop script")
CoverTitle.Text = L("คู่มือการใช้งาน\nshawtyX", "User Guide\nshawtyX")
CoverSub.Text = L("Native Southerner  ·  v6.26", "Native Southerner  ·  v6.26")
for i, b in ipairs(tocBtns) do
local on = (i == cur)
b.Text = string.format("  %d.  %s", i, L(GUIDE[i][1], GUIDE[i][2]))
b.BackgroundTransparency = on and 0 or 1
b.TextColor3 = on and PAPER or INK
b.Font = on and F_BOLD or F_MED
end
RTitle.Text = L(g[1], g[2])
RBody.Text = L(g[3], g[4])
RScroll.CanvasPosition = Vector2.new(0, 0)
PageNo.Text = string.format("%d / %d", cur, #GUIDE)
PrevB.Visible = cur > 1
NextB.Visible = cur < #GUIDE
end
render()
local function flip(dir, after)
local fromRight = dir > 0
local sheet = new("Frame", { AnchorPoint = Vector2.new(fromRight and 0 or 1, 0), Position = UDim2.fromOffset(HALF, 0),
Size = UDim2.fromOffset(HALF, BH), BackgroundColor3 = fromRight and PAPER or PAPER2, BorderSizePixel = 0, ZIndex = 38 }, { corner(10) })
new("UIGradient", { Rotation = fromRight and 0 or 180,
Color = ColorSequence.new(Color3.fromRGB(205, 192, 165), Color3.fromRGB(250, 244, 230)) }).Parent = sheet
sheet.Parent = BookF
after()
local t1 = tw(sheet, 0.2, { Size = UDim2.fromOffset(0, BH) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
t1.Completed:Wait()
sheet.AnchorPoint = Vector2.new(fromRight and 1 or 0, 0)
sheet.BackgroundColor3 = fromRight and PAPER2 or PAPER
local t2 = tw(sheet, 0.2, { Size = UDim2.fromOffset(HALF, BH) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
t2.Completed:Wait()
tw(sheet, 0.12, { BackgroundTransparency = 1 }).Completed:Wait()
sheet:Destroy()
end
function BookAPI.go(i)
if busy or not isOpen or i == cur or i < 1 or i > #GUIDE then return end
busy = true
local dir = i > cur and 1 or -1
task.spawn(function()
flip(dir, function() cur = i; render() end)
busy = false
end)
end
PrevB.MouseButton1Click:Connect(function() BookAPI.go(cur - 1) end)
NextB.MouseButton1Click:Connect(function() BookAPI.go(cur + 1) end)
openBook = function()
if busy or isOpen then return end
busy = true
render()
Overlay.Visible = true
Overlay.BackgroundTransparency = 1
local a = FX.avail()
if FX.compact then
Overlay.Parent, Overlay.Size, Overlay.Position = gui, UDim2.fromScale(1, 1), UDim2.new()
FX.bookScale = math.min(1, (a.X - 16) / BW, (a.Y - 12) / BH)
else
Overlay.Parent, Overlay.Size, Overlay.Position = Main, UDim2.new(1, 0, 1, -55), UDim2.fromOffset(0, 55)
FX.bookScale = 1
end
BookScale.Scale = 0.55 * FX.bookScale
LeftPage.Size = UDim2.fromOffset(0, BH)
RightIn.Visible = false
Cover.Size = UDim2.fromOffset(HALF, BH)
Cover.Visible = true
task.spawn(function()
tw(Overlay, 0.3, { BackgroundTransparency = 0.45 })
tw(BookScale, 0.4, { Scale = FX.bookScale }, Enum.EasingStyle.Back, Enum.EasingDirection.Out).Completed:Wait()
task.wait(0.1)
RightIn.Visible = true
tw(Cover, 0.35, { Size = UDim2.fromOffset(0, BH) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
Cover.Visible = false
tw(LeftPage, 0.35, { Size = UDim2.fromOffset(HALF, BH) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out).Completed:Wait()
isOpen, busy = true, false
end)
end
local function closeBook()
if busy or not isOpen then return end
busy = true
task.spawn(function()
tw(LeftPage, 0.3, { Size = UDim2.fromOffset(0, BH) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Wait()
Cover.Visible = true
Cover.Size = UDim2.fromOffset(0, BH)
tw(Cover, 0.3, { Size = UDim2.fromOffset(HALF, BH) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out).Completed:Wait()
tw(Overlay, 0.25, { BackgroundTransparency = 1 })
tw(BookScale, 0.25, { Scale = 0.55 * FX.bookScale }, Enum.EasingStyle.Back, Enum.EasingDirection.In).Completed:Wait()
Overlay.Visible = false
isOpen, busy = false, false
end)
end
CloseB.MouseButton1Click:Connect(closeBook)
Overlay.MouseButton1Click:Connect(function()
local m = UserInputService:GetMouseLocation()
local inset = 36
pcall(function() inset = game:GetService("GuiService"):GetGuiInset().Y end)
local p, s = BookF.AbsolutePosition, BookF.AbsoluteSize
local my = m.Y - inset
if m.X < p.X or m.X > p.X + s.X or my < p.Y or my > p.Y + s.Y then closeBook() end
end)
track(UserInputService.InputBegan:Connect(function(i, gp)
if gp or not isOpen then return end
if i.KeyCode == Enum.KeyCode.Right or i.KeyCode == Enum.KeyCode.D then BookAPI.go(cur + 1)
elseif i.KeyCode == Enum.KeyCode.Left or i.KeyCode == Enum.KeyCode.A then BookAPI.go(cur - 1)
elseif i.KeyCode == Enum.KeyCode.Escape then closeBook() end
end))
BookAPI.refresh = render
end
sectionLabel(P_Fish, "🚤 ออกเรือตกทะเล (ได้เงินเยอะสุด)", "🚤 SEA FARM (best income)")
actionButton(P_Fish, "⭐ เปิดครบชุด ออกเรือ + ขาย + เติมน้ำมัน", "⭐ One-tap Sea Farm Setup", "กดปุ่มเดียว ตั้งค่าที่จำเป็นให้ทั้งหมด แล้วเริ่มเลย", "Sets every needed option and starts", "เริ่ม", "START", function()
for _, k in ipairs(MAIN_MODES) do if k ~= "AutoSea" and Cfg[k] then Cfg[k] = false; stopMode(k) end end
Cfg.SeaRefuel, Cfg.SeaTow, Cfg.SeaReset, Cfg.AutoBucket, Cfg.AntiAFK, Cfg.AutoGreatKeep = true, true, true, true, true, true
Cfg.SeaSpot, Cfg.FishMinPrice = 1, 0
local vh = Cfg._VH
vh.sellFail, vh.fuelFail, vh.dryFail, vh.lvCap, vh.spot, vh.forceSell = 0, 0, 0, nil, nil, nil
Cfg.AutoSea = true
paintToggles()
notify(L("เปิดโหมดออกเรือครบชุดแล้ว · ปล่อยไว้ได้เลย", "Sea farm is on · you can leave it"))
end)
textCard(P_Fish, "• โหมดนี้ขายปลาและเติมน้ำมันเอง ไม่ต้องเปิด Auto Farm Fish หรือ \"ขายเมื่อถังเต็ม\"\n• อย่าเปิด Auto Farm Fish พร้อมกัน เปิดอันใดอันหนึ่ง อีกอันจะปิดเอง แล้วเรือจะไม่กลับไปขาย",
"• This mode sells and refuels by itself, you don't need Auto Farm Fish or \"Auto Sell When Full\"\n• Don't turn on Auto Farm Fish with it: only one runs, and the boat will stop selling")
toggle(P_Fish, "AutoSea", "ออกเรือตกปลาอัตโนมัติ", "Auto Sea Fishing", "เรียกเรือ → ขับออกทะเล → ตกจนเต็ม → จอดท่าขาย → วนใหม่", "Call boat → sail out → fill up → dock & sell → repeat")
selector(P_Fish, "SeaSpot", "จุดตกปลา", "Fishing Spot", { "อัตโนมัติ / Auto", "OpenSea · Lv1+", "RockIsland · Lv1+", "DeepSea · Lv2+", "FarDeep · Lv3", "เกาะตาปูน / Koh Tapun · Lv1+" }, function() Cfg._VH.spot = nil end)
toggle(P_Fish, "SeaRefuel", "เติมน้ำมันอัตโนมัติ", "Auto Refuel", "น้ำมันต่ำกว่า 60% → จอดที่ปั๊มตอนกลับมาขาย · ต่ำกว่า 25% → กลับไปเติมเลย", "Below 60% → docks at the fuel pump on sell trips")
toggle(P_Fish, "SeaTow", "เรียกลุงเรือลากเมื่อพาหนะอยู่ไกล", "Pay Tow When Vehicle Is Far", "เสียค่าลากในเกม", "Costs in-game money")
toggle(P_Fish, "SeaReset", "รีเซ็ตตัวกลับแพเมื่ออยู่ไกล", "Reset To Raft When Far", "ตาย 1 รอบเพื่อกลับแพ · ไม่ทำตอนติดดาว/ถือของ", "Respawns at your raft · never while wanted or carrying")
toggle(P_Fish, "AutoBuyBoat", "ซื้อเรือระดับถัดไปเมื่อเงินพอ (ทดลอง)", "Auto Buy Next Boat (beta)", "หลังขายปลา ขับไปอู่แล้วซื้อ Lv2 / Lv3", "After selling, sails to the garage and buys Lv2 / Lv3")
slider(P_Fish, "BoatKeepMoney", "เก็บเงินไว้อย่างน้อย (ไม่เอาไปซื้อเรือ)", "Keep At Least (not spent on boats)", 0, 500000, 10000, " ฿")
sectionLabel(P_Fish, "ตกปลาที่ยืนอยู่", "FISH WHERE YOU STAND")
toggle(P_Fish, "AutoFish", "Auto Farm Fish", "Auto Farm Fish", "เหวี่ยง + ตวัด + ดึงปลา อัตโนมัติ", "Cast + hook + reel automatically")
do
local c = card(P_Fish, 64)
T2(new("TextLabel", { Size = UDim2.new(1, -28, 0, 22), Position = UDim2.fromOffset(14, 9), BackgroundTransparency = 1, Parent = c,
TextColor3 = T.White, TextSize = SZ.title, Font = F_BOLD, TextXAlignment = Enum.TextXAlignment.Left }), "เบ็ดที่ใช้ตกปลา", "Rod to Use")
local sub = new("TextLabel", { Size = UDim2.new(1, -28, 0, 20), Position = UDim2.fromOffset(14, 33), BackgroundTransparency = 1, Parent = c,
Text = "", TextColor3 = T.Gray, TextSize = SZ.desc, Font = F_REG, TextXAlignment = Enum.TextXAlignment.Left,
TextTruncate = Enum.TextTruncate.AtEnd })
local list = new("Frame", { Size = UDim2.new(1, -28, 0, 0), Position = UDim2.fromOffset(14, 60), BackgroundTransparency = 1 },
{ new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }) })
list.Parent = c
local ROW = 38
local function row(i, id, title, info, selected)
local b = new("TextButton", { Size = UDim2.new(1, 0, 0, ROW), BackgroundColor3 = selected and T.GoldBg or T.Bg, Text = "",
AutoButtonColor = false, LayoutOrder = i }, { corner(8), stroke(selected and T.Gold or T.Line, 1, selected and 0.15 or 0.3) })
b.Parent = list
local ring = new("Frame", { Size = UDim2.fromOffset(16, 16), Position = UDim2.new(0, 10, 0.5, -8), BackgroundTransparency = 1 },
{ corner(8), stroke(selected and T.GoldLight or T.Gray, 1.5, 0) })
ring.Parent = b
if selected then
local dot = new("Frame", { Size = UDim2.fromOffset(8, 8), Position = UDim2.fromOffset(4, 4), BackgroundColor3 = T.GoldLight }, { corner(4) })
dot.Parent = ring
end
new("TextLabel", { Size = UDim2.new(0.45, -34, 1, 0), Position = UDim2.fromOffset(34, 0), BackgroundTransparency = 1, Parent = b,
Text = title, TextColor3 = selected and T.GoldLight or T.White, TextSize = SZ.desc + 1, Font = F_BOLD,
TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
new("TextLabel", { Size = UDim2.new(0.55, -10, 1, 0), Position = UDim2.new(0.45, 0, 0, 0), BackgroundTransparency = 1, Parent = b,
Text = info, TextColor3 = T.Gray, TextSize = SZ.desc - 1, Font = F_REG,
TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd })
FX.press(b)
FX.ripple(b)
b.MouseButton1Click:Connect(function()
if Cfg.RodChoice == id then return end
Cfg.RodChoice = id
task.defer(Cfg._rodRebuild)
notify(L("เบ็ดที่ใช้: ", "Rod: ") .. (id == "best" and L("ดีที่สุด (อัตโนมัติ)", "Best (auto)") or RodLib.name(id)))
end)
end
local function info(id, tier)
local s = "Lv" .. tostring(tier)
local pw = RodLib.power[id]
if pw then s = s .. "  ·  " .. L("แรง ", "Pow ") .. pw end
local o = RodLib.odds[id]
if o then s = s .. "  ·  Epic " .. o[1] .. "%  ·  Legend " .. o[2] .. "%" end
return s
end
local function rebuild()
if not c.Parent then return end
for _, ch in ipairs(list:GetChildren()) do if ch:IsA("TextButton") then ch:Destroy() end end
local l = RodLib.list()
if #l == 0 then
sub.Text = L("ไม่มีเบ็ดในกระเป๋า · ซื้อเบ็ดที่ร้านก่อน", "No rod in your backpack · buy one at the shop")
sub.TextColor3 = T.Red
c.Size = UDim2.new(1, 0, 0, 64)
return
end
sub.TextColor3 = T.Gray
local cur = RodLib.pick()
local missing = Cfg.RodChoice ~= "best" and cur.id ~= Cfg.RodChoice
sub.Text = L("ตอนนี้ใช้: ", "Using: ") .. RodLib.name(cur.id) .. "  ·  " .. L("มี ", "Own ") .. #l .. L(" คัน", " rods")
.. (missing and L("  ·  คันที่เลือกไม่อยู่ในกระเป๋า → ใช้ดีสุดแทน", "  ·  chosen rod missing → using best") or "")
do
local np = RodLib.price(l[1].tier + 1)
if np and not missing then sub.Text = sub.Text .. L("  ·  คันถัดไป ฿", "  ·  next ฿") .. np end
end
local sel = missing and "best" or Cfg.RodChoice
row(0, "best", L("ดีที่สุด (อัตโนมัติ)", "Best (auto)"), L("ตอนนี้ = ", "now = ") .. RodLib.name(l[1].id), sel == "best")
for i, r in ipairs(l) do row(i, r.id, RodLib.name(r.id), info(r.id, r.tier), sel == r.id) end
local n = #l + 1
list.Size = UDim2.new(1, -28, 0, n * ROW + (n - 1) * 6)
c.Size = UDim2.new(1, 0, 0, 60 + n * ROW + (n - 1) * 6 + 12)
end
Cfg._rodRebuild = rebuild
table.insert(renders, rebuild)
rebuild()
local function hook(cont)
if not cont then return end
track(cont.ChildAdded:Connect(function(t) if t:IsA("Tool") then task.defer(rebuild) end end))
track(cont.ChildRemoved:Connect(function(t) if t:IsA("Tool") then task.defer(rebuild) end end))
end
hook(LP:FindFirstChild("Backpack"))
hook(LP.Character)
track(LP.CharacterAdded:Connect(function(ch)
task.wait(1)
hook(ch)
hook(LP:FindFirstChild("Backpack"))
rebuild()
end))
end
toggle(P_Fish, "AutoBuyRod", "ซื้อเบ็ดที่ดีกว่าอัตโนมัติ", "Auto Buy Better Rod", "ตอนไปขายปลา ถ้าเงินพอจะซื้อเบ็ดระดับสูงสุดที่ซื้อได้", "On sell trips, buys the best rod you can afford")
slider(P_Fish, "RodKeepMoney", "เก็บเงินไว้อย่างน้อย (ไม่เอาไปซื้อเบ็ด)", "Keep At Least (not spent on rods)", 0, 200000, 5000, " ฿")
actionButton(P_Fish, "ซื้อเบ็ดตอนนี้", "Buy Rod Now", "ไปแม่ค้าปลา ซื้อเบ็ดที่ดีกว่า แล้วกลับ", "Go to the fish market, buy a better rod, come back", "ซื้อ", "BUY", function()
local lv, price, nextPrice = RodLib.nextBuy()
if not lv then
notify(nextPrice and (L("เงินไม่พอ · เบ็ดถัดไป ฿", "Not enough money · next rod ฿") .. nextPrice) or L("มีเบ็ดดีที่สุดแล้ว", "You already own the best rod"))
return
end
RodLib.buyTrip()
end)
slider(P_Fish, "FishMinPrice", "ปล่อยปลาที่ราคาต่ำกว่า (0 = เก็บหมด)", "Release Fish Cheaper Than (0 = keep all)", 0, 3000, 25, " ฿")
toggle(P_Fish, "FishKeepRare", "เก็บปลาหายาก/กลายพันธุ์เสมอ", "Always Keep Rare / Mutated", "ไม่ปล่อย Epic, Legend, ทอง, รุ้ง แม้ราคาต่ำกว่าที่ตั้ง", "Never releases Epic, Legend, Gold, Rainbow")
toggle(P_Fish, "AutoBucket", "ใส่ถังอัตโนมัติ", "Auto Bucket", "ใส่ปลาที่ถืออยู่ลงถัง", "Put held fish in the bucket")
toggle(P_Fish, "AutoGreatKeep", "เก็บปลาหายากทันที", "Instant Keep Great Catch", "ปลา Epic/Legend: ข้ามการ์ดโชว์ 7-12 วิ ตกต่อเลย", "Epic/Legend fish: skip the 7-12s card, keep fishing")
toggle(P_Fish, "ReleaseBig","ปล่อยปลาตัวใหญ่", "Release Big Fish", "ปล่อยปลาที่ใส่ถังไม่ได้", "Release fish that can't go in the bucket")
toggle(P_Fish, "KeepIllegal", "เก็บปลาผิดกฎหมาย", "Keep Illegal Fish", "ปิด = ปล่อยคืน (ปลอดภัยกว่า)", "Off = release (safer)")
slider(P_Fish, "Power", "แรงเหวี่ยง", "Cast Power", 0.1, 1, 0.05, "")
sectionLabel(P_Fish, "ขายอัตโนมัติ", "AUTO SELL")
toggle(P_Fish, "AutoSell", "ขายเมื่อถังเต็ม", "Auto Sell When Full", "ไปแม่ค้าปลา ขาย แล้วกลับจุดเดิม", "Go to market, sell, come back")
slider(P_Fish, "SellEvery", "ขายทุก N ตัว (0 = ถังเต็ม)", "Sell Every N Fish (0 = full)", 0, 200, 1, "")
actionButton(P_Fish, "ขายตอนนี้", "Sell Now", "ขายปลา + ปูทั้งหมด", "Sell all fish + crabs", "ขาย", "SELL", sellFishTrip)
sectionLabel(P_Crab, "ไซปู", "CRAB TRAP")
toggle(P_Crab, "AutoCrab", "กู้ไซอัตโนมัติ", "Auto Crab Trap", "กู้ไซ → วางซ้ำ → ขายปู", "Pull → re-drop → sell crabs")
slider(P_Crab, "CrabMinItems", "กู้เมื่อปู ≥", "Pull When Items ≥", 1, 6, 1, "")
slider(P_Crab, "CrabSellPct", "ขายเมื่อกระเป๋าเต็ม", "Sell Bag At", 1, 100, 1, "%")
toggle(P_Crab, "CrabRebait", "ใส่เหยื่อวางซ้ำ", "Re-bait & Drop", "ปิด = พับไซ", "Off = fold trap")
toggle(P_Crab, "CrabBuyBait", "ซื้อเหยื่ออัตโนมัติ", "Auto Buy Bait", "ซื้อ bait_chunk ตอนไปขาย", "Buy bait_chunk when selling")
actionButton(P_Crab, "ขายปูตอนนี้", "Sell Crabs Now", "ไปขายปูในกระเป๋า", "Sell the crab bag now", "ขาย", "SELL", crabSellTrip)
sectionLabel(P_Orch, "🛵 ขโมยทุเรียนด้วยรถพ่วง", "🛵 DURIAN RUN (sidecar)")
toggle(P_Orch, "AutoDurian", "ขโมยทุเรียนอัตโนมัติ (ขี่รถ)", "Auto Durian Run", "เรียกรถ → เข้าสวน → ใส่ตะกร้าจนเต็ม → ขับไปขาย (ต้องมี Pole)", "Call bike → orchard → fill the basket → drive to sell (needs Pole)")
toggle(P_Orch, "BikeGhost", "ขับทะลุเป็นเส้นตรง", "Drive Through (straight line)", "ทะลุทุกอย่าง วิ่งบนผิวน้ำได้ · ปิด = ขับตามถนน", "Passes through everything, rides over water · off = follow roads")
slider(P_Orch, "BikeSpeed", "ความเร็วรถตอนขับทะลุ (ปกติ 58)", "Drive-Through Speed (normal 58)", 40, 80, 2, " st/s")
selector(P_Orch, "DurType", "ประเภททุเรียน", "Durian Type", { "ทั้งหมด / All", "กลายพันธุ์ / Mutant", "ลูกใหญ่ / Large", "ลูกกลาง / Medium", "ลูกเล็ก / Small" })
toggle(P_Orch, "DurPrefer", "เน้นกลายพันธุ์ / ลูกใหญ่ก่อน", "Prefer Mutant / Large", "ลูกแพงก่อน ถ้าไม่ไกลเกิน", "Takes the valuable ones first")
toggle(P_Orch, "DurDodge", "หลบคนสวน / ตำรวจ (ขับหนี)", "Dodge Owners / Police", "เห็นคนสวน/ตำรวจเข้าใกล้ หรือติดดาว → ขึ้นรถขับหนีทันที", "Owner/police close or wanted → mounts and drives off")
slider(P_Orch, "DurAvoid", "ไม่สอยลูกที่คนสวนอยู่ใกล้กว่า", "Skip Fruit If Owner Within", 50, 200, 5, " st")
slider(P_Orch, "CopAvoid", "ไม่สอยลูกที่ตำรวจอยู่ใกล้กว่า", "Skip Fruit If Police Within", 50, 250, 5, " st")
toggle(P_Orch, "AutoCuff", "ดิ้นหลุดกุญแจมือ (เกมกดรัว)", "Auto Struggle (tap game)", "เฉพาะเกมกดรัว · เกมกดตามจังหวะต้องกดเอง", "Tap game only · the timing game is manual")
toggle(P_Orch, "DurStopQuota", "หยุดเมื่อโควตาราคาเต็มหมด", "Stop When Quota Is Used Up", "ปิด = ขโมยต่อได้ แต่ราคาลดมาก", "Off = keeps going at a much lower price")
sectionLabel(P_Orch, "สอย / เก็บ", "HARVEST")
toggle(P_Orch, "AutoOrchard", "สวนผลไม้อัตโนมัติ", "Auto Orchard", "สอย/เก็บ → ขายที่พ่อค้า (ต้องมี Pole)", "Cut/pick → sell (needs Pole)")
toggle(P_Orch, "OrchDurian", "ทุเรียน (เสี่ยงโดนจับสูง!)", "Durian (high arrest risk!)", "เจ้าของวิ่งมาจับเกือบทุกครั้ง · ของแบกหนักวิ่งหนีไม่ทัน", "Owners rush in almost every time · too heavy to outrun")
toggle(P_Orch, "OrchPalm", "ปาล์ม", "Palm", "Pole/Chisel · ถือทีละ 1", "Pole/Chisel · carry 1")
toggle(P_Orch, "OrchSator", "สะตอ", "Sator", "Pole · ถือซ้อนได้ 3", "Pole · stack 3")
toggle(P_Orch, "OrchCoconut", "มะพร้าว (พื้น)", "Coconut (ground)", "เก็บจากพื้น · ซ้อนได้ 2", "Ground pickup · stack 2")
toggle(P_Orch, "OrchPreferDropped", "เก็บผลที่ตกก่อน", "Prefer Dropped Fruit", "เร็วกว่า", "Faster")
sectionLabel(P_Orch, "กันโดนดึงกลับ", "ANTI PULL-BACK")
toggle(P_Orch, "UseGates", "เข้า-ออกทางประตูสวน", "Use Orchard Gates", "ไม่ข้ามรั้ว เดินทางผ่านประตู G2/G3/G5/G6", "Never cross fences, route via gates")
toggle(P_Orch, "AvoidOwner", "หลบเจ้าของสวน", "Avoid Orchard Owner", "เช็คระยะ+มุมมอง+สิ่งบัง · เห็นเมื่อไหร่หนีออกทันที", "Range+FOV+cover check · flee the moment you're seen")
toggle(P_Orch, "OrchNightOnly", "ขโมยเฉพาะกลางคืน", "Steal at Night Only", "กลางคืนเห็นแค่ 35 studs แต่ได้ยินไกลกว่าและวิ่งไล่เร็วกว่า", "Sees only 35 studs at night, but hears farther and chases faster")
slider(P_Orch, "OwnerAvoid", "ระยะหลบเจ้าของ (ยิ่งไกลยิ่งปลอดภัย)", "Owner Avoid Distance (farther = safer)", 60, 250, 10, " st")
actionButton(P_Orch, "ขายของที่ถือ", "Sell Carried", "ขายผลไม้/ยางที่ถืออยู่", "Sell what you carry", "ขาย", "SELL", sellAtFruitBuyer)
sectionLabel(P_Orch, "น้ำยาง", "LATEX")
toggle(P_Orch, "AutoLatex", "เก็บน้ำยางอัตโนมัติ", "Auto Latex Cups", "ต้องมี Rubber Can", "Needs a Rubber Can")
sectionLabel(P_Rubber, "งานกรีดยาง", "RUBBER JOB")
toggle(P_Rubber, "AutoRubber", "กรีดยางอัตโนมัติ", "Auto Rubber Job", "สมัครงาน + เดินไปกรีดทีละต้น", "Sign up + tap tree by tree")
textCard(P_Rubber, "• เดินจริงระหว่างต้น (กันโดนจับวาร์ป)\n• เวลากรีด/ทางมีดสุ่มให้เหมือนคน\n• ระหว่างเข้ากะ ตกปลา/ขายของไม่ได้",
"• Walks between trees (no warp)\n• Human-like random timing and knife path\n• Fishing/selling is blocked during a shift")
sectionLabel(P_Spear, "ยิงฉมวก", "SPEARFISHING")
toggle(P_Spear, "AutoSpear", "ยิงฉมวกอัตโนมัติ", "Auto Spearfishing", "ต้องมี SpearGear · จุด RockIsland", "Needs SpearGear · RockIsland")
textCard(P_Spear, "ใช้ Auto Bucket / Auto Sell จากหน้าตกปลา", "Uses Auto Bucket / Auto Sell from the Fishing tab")
sectionLabel(P_Raft, "สวนผัก", "GARDEN")
toggle(P_Raft, "AutoGarden", "สวนผักอัตโนมัติ", "Auto Garden", "เก็บ/ถอน/ปลูก ทุก 90 วิ", "Harvest/uproot/plant every 90 s")
selector(P_Raft, "GardenSeedIdx", "เมล็ดที่จะปลูก", "Seed to Plant", GARDEN_PLANTS)
toggle(P_Raft, "GardenBuySeed", "ซื้อเมล็ดอัตโนมัติ", "Auto Buy Seed", "ซื้อเมล็ดที่เลือกเมื่อหมด", "Buy the chosen seed when out")
toggle(P_Raft, "GardenSell", "ขายผักอัตโนมัติ", "Auto Sell Vegetables", "ไปขายหลังเก็บ", "Sell after harvesting")
actionButton(P_Raft, "ทำสวนตอนนี้", "Garden Now", "ทำ 1 รอบทันที", "Run one pass now", "เริ่ม", "RUN", gardenPass)
sectionLabel(P_Raft, "กระชังปลา", "FISH CAGE")
toggle(P_Raft, "AutoCageFeed", "ให้อาหารกระชัง", "Auto Feed Cages", "คูลดาวน์ 180 วิ ต่อกระชัง", "180 s cooldown per cage")
toggle(P_Raft, "CageBuyFeed", "ซื้ออาหารอัตโนมัติ", "Auto Buy Feed", "ซื้อ feed_bag เมื่อหมด", "Buy feed_bag when empty")
sectionLabel(P_Raft, "แพ", "RAFT")
toggle(P_Raft, "AutoUpgradeRaft", "อัปเกรดแพอัตโนมัติ", "Auto Upgrade Raft", "เมื่อเงินพอ", "When affordable")
actionButton(P_Raft, "อัปเกรดตอนนี้", "Upgrade Now", "ลองอัปเกรดทันที", "Try upgrading now", "อัป", "UPGRADE", upgradePass)
sectionLabel(P_Reward, "รางวัลฟรี", "FREE REWARDS")
toggle(P_Reward, "AutoClaims", "รับรางวัลทั้งหมด", "Auto Claim All", "รายวัน · เควส · จดหมาย · สมุดปลา", "Daily · Quests · Mail · Fish Book")
actionButton(P_Reward, "รับตอนนี้", "Claim Now", "รับรางวัลที่รับได้ทั้งหมด", "Claim everything available", "รับ", "CLAIM", claimsPass)
sectionLabel(P_Reward, "จุติ", "REBIRTH")
toggle(P_Reward, "AutoRebirth", "จุติอัตโนมัติ", "Auto Rebirth", "⚠ ของที่ยังไม่ขายจะหาย", "⚠ Unsold items are lost")
actionButton(P_Reward, "จุติตอนนี้", "Rebirth Now", "จุติทันทีถ้าพร้อม", "Rebirth now if ready", "จุติ", "REBIRTH", rebirthCheck)
sectionLabel(P_Set, "ภาษา & หน้าต่าง", "LANGUAGE & WINDOW")
local langIdx = { th = 1, en = 2 }
Cfg.LangIdx = langIdx[Cfg.Lang]
selector(P_Set, "LangIdx", "ภาษา", "Language", { "ไทย (TH)", "English (EN)" }, function(i) setLang(i == 2 and "en" or "th") end)
slider(P_Set, "UIScale", "ขนาด UI", "UI Scale", 0.7, 1.4, 0.05, "x", function()
UIScaleObj.Scale = FX.fit()
FX.place(Main.Position.X.Offset, Main.Position.Y.Offset)
end)
sectionLabel(P_Set, "🤖 AI ผู้ช่วยตรวจบัค", "🤖 AI HELPER")
toggle(P_Set, "AIBubble", "ปุ่มลอย 🤖", "Floating 🤖 Button", "แตะเพื่อเปิดหน้าต่าง AI · ลากย้ายได้", "Tap to open the AI window · draggable")
toggle(P_Set, "AIWatch", "แจ้งเตือนเมื่อเจอปัญหา", "Alert On Problems", "AI เฝ้าดูให้ตลอด เจออาการผิดปกติจะขึ้นจุดแดง", "Watches all the time, shows a red dot when something is wrong")
sectionLabel(P_Set, "ลดแลค / เพิ่ม FPS", "PERFORMANCE / FPS")
slider(P_Set, "FpsCap", "จำกัด FPS (240 = ไม่จำกัด)", "FPS Cap (240 = unlimited)", 15, 240, 5, "", applyFpsCap)
toggle(P_Set, "LowGfx", "กราฟิกต่ำสุด", "Lowest Graphics", "ตั้ง QualityLevel = 1", "Set QualityLevel = 1")
toggle(P_Set, "NoShadow", "ปิดเงา", "No Shadows", "ปิด GlobalShadows", "Disable GlobalShadows")
toggle(P_Set, "NoEffects", "ปิดหมอก/เอฟเฟกต์", "No Fog / Post FX", "Bloom, Blur, SunRays, Atmosphere", "Bloom, Blur, SunRays, Atmosphere")
toggle(P_Set, "NoParticles", "ปิดอนุภาค", "No Particles", "ควัน ไฟ ประกาย เส้นแสง", "Smoke, fire, sparkles, beams")
toggle(P_Set, "NoTextures", "ปิดลายพื้นผิว", "No Textures", "ซ่อน Decal/Texture", "Hide Decals/Textures")
toggle(P_Set, "LowMaterial", "วัสดุเรียบ", "Smooth Materials", "เปลี่ยนทุกชิ้นเป็น SmoothPlastic (หนักตอนเปิด)", "All parts SmoothPlastic (heavy once)")
toggle(P_Set, "LowWater", "น้ำนิ่ง", "Calm Water", "ปิดคลื่น/แสงสะท้อนน้ำ", "No waves/reflection")
toggle(P_Set, "No3D", "ปิดการเรนเดอร์ 3D", "Disable 3D Rendering", "จอขาว ใช้ทรัพยากรน้อยสุด (AFK)", "Blank screen, lowest usage (AFK)")
actionButton(P_Set, "ลดแลคทั้งหมด", "Boost All", "เปิดทุกตัว ยกเว้นปิด 3D และวัสดุเรียบ (หนัก)", "Enable all except Disable 3D and Smooth Materials (heavy)", "เปิด", "BOOST", function()
for _, k in ipairs({ "LowGfx", "NoShadow", "NoEffects", "NoParticles", "NoTextures", "LowWater" }) do
if not Cfg[k] then Cfg[k] = true; pcall(Perf[k], true) end
end
paintToggles()
end)
actionButton(P_Set, "คืนค่ากราฟิก", "Restore Graphics", "ปิดตัวเลือกลดแลคทั้งหมด", "Turn every performance option off", "คืนค่า", "RESET", function()
restoreAllPerf(); paintToggles()
end)
sectionLabel(P_Set, "การเคลื่อนที่ & เซิร์ฟ", "MOVEMENT & SERVER")
local MOVE_NAMES_TH = { "วาร์ปทีละช่วง", "วิ่งเร็ว", "บินนุ่ม", "เดินปกติ (แนะนำ)" }
local MOVE_NAMES_EN = { "Step teleport", "Run fast", "Smooth fly", "Normal walk (best)" }
local moveNames = {}
for i = 1, 4 do moveNames[i] = MOVE_NAMES_TH[i] end
table.insert(renders, function()
for i = 1, 4 do moveNames[i] = L(MOVE_NAMES_TH[i], MOVE_NAMES_EN[i]) end
end)
selector(P_Set, "MoveMode", "วิธีเดินทาง (ตอนเดินเท้า)", "Movement Mode (on foot)", moveNames)
textCard(P_Set, "ℹ โหมดออกเรือ และ ขโมยทุเรียนด้วยรถ ใช้การขับพาหนะเสมอ ไม่ใช้วิธีเดินทางข้อนี้", "ℹ Sea Farm and Durian Run always drive the vehicle, they ignore this setting")
textCard(P_Set,
"• เดินปกติ (แนะนำ · ค่าเริ่ม): เดินจริงตามทางด้วยความเร็วปกติของเกม ไม่วาร์ป ไม่บิน → ไม่โดนดึงกลับ · ไม่เดินลงน้ำ · เดินไปไม่ถึงจะข้ามไปเป้าหมายอื่น · ใช้กับไซปู/ฉมวกไม่ได้ (อยู่กลางน้ำ)\n• วาร์ปทีละช่วง: กระโดดทีละ ≤45 studs ทุก 0.3 วิ ไม่เกินลิมิตตัวจับวาร์ปของเกม (68 studs / 0.25 วิ) · ถ้าโดนดึงกลับจะรอแล้วลองใหม่ด้วยช่วงสั้นลง\n• วิ่งเร็ว: วิ่งจริงตามทางบก ไม่เดินลงน้ำ · ถ้าไปทางบกไม่ได้ (ไซปู/ฉมวกอยู่ในน้ำ) จะวาร์ปทีละช่วงแทน ถ้าเปิด 'อนุญาตวาร์ปสำรอง'\n• บินนุ่ม: ลอยเป็นเส้นตรงตามความเร็วบิน\n• ยังโดนดึงกลับ? ลด 'ระยะต่อช่วง' หรือเพิ่ม 'หน่วงต่อช่วง'",
"• Normal walk (recommended · default): real walking at the game's normal speed, no teleport, no flying → never pulled back · avoids water · skips unreachable targets · can't do crab/spear (in water)\n• Step teleport: hops ≤45 studs every 0.3 s, under the game's warp limit (68 studs / 0.25 s) · if pulled back it waits and retries with shorter hops\n• Run fast: real running on land, never into water · if there's no land route (crab/spear are in water) it step-teleports when 'Allow Teleport Fallback' is on\n• Smooth fly: straight-line flight at fly speed\n• Still pulled back? Lower 'Hop distance' or raise 'Hop delay'")
slider(P_Set, "HopDist", "ระยะต่อช่วง (วาร์ปทีละช่วง)", "Hop Distance (step teleport)", 10, 60, 1, " st")
slider(P_Set, "HopDelay", "หน่วงต่อช่วง", "Hop Delay", 0.26, 0.8, 0.02, " s")
slider(P_Set, "RunSpeed", "ความเร็ววิ่ง (โหมดวิ่งเร็ว)", "Run Speed (Run fast mode)", 16, 100, 2, "")
toggle(P_Set, "RunFallbackTp", "อนุญาตวาร์ปสำรอง", "Allow Teleport Fallback",
"โหมดวิ่ง: ถ้าเดินไปไม่ได้/ปลายทางเป็นน้ำ ให้วาร์ปแทน (ปิด = เดินอย่างเดียว)",
"Run mode: teleport when unwalkable / target on water (off = walk only)")
slider(P_Set, "TravelSpeed", "ความเร็วบิน (โหมดบินนุ่ม)", "Fly Speed (Smooth fly mode)", 30, 140, 5, " st/s")
toggle(P_Set, "AntiDrown", "กันจมน้ำ", "Anti-Drown", "ถ้าตกน้ำ/ว่ายน้ำ จะพากลับจุดปลอดภัยล่าสุด", "If swimming, return to the last safe spot")
sectionLabel(P_Set, "ทะลุสิ่งกีดขวาง", "GHOST WALK")
toggle(P_Set, "GhostWalk", "ทะลุเฉพาะตอนเดินอัตโนมัติ", "Ghost While Auto-Walking",
"ไม่ติดรั้ว/ต้นไม้/บ้าน ตอนสคริปต์พาเดิน · หาทางไม่เจอจะเดินตรงทะลุไป (ไม่ผ่านน้ำ)",
"No snagging on fences/trees/houses while the script walks · walks straight through when no path (avoids water)")
toggle(P_Set, "Ghost", "ทะลุตลอดเวลา", "Ghost Always", "เดินทะลุทุกอย่างแม้ตอนบังคับเอง", "Pass through everything even when you control it")
actionButton(P_Set, "ย้ายเซิร์ฟตอนนี้", "Server Hop Now", "ไปเซิร์ฟที่คนน้อยที่สุด", "Go to the emptiest server", "ย้าย", "HOP", function() serverHop("manual") end)
toggle(P_Set, "AutoHopCrowd", "ย้ายเซิร์ฟอัตโนมัติเมื่อคนเยอะ", "Auto Hop When Crowded", "คนในเซิร์ฟครบตามที่ตั้ง → ย้ายไปเซิร์ฟที่คนน้อยที่สุด", "Server reaches the count → hop to the emptiest one")
slider(P_Set, "HopAt", "ย้ายเมื่อคนในเซิร์ฟครบ (รวมเรา)", "Hop When Players Reach (incl. you)", 2, 20, 1, " คน")
toggle(P_Set, "HopReexec", "รันต่ออัตโนมัติเมื่อเข้าเซิร์ฟใหม่", "Auto Resume In New Server", "ย้ายเซิร์ฟ · เกมรี · หลุดแล้วเข้าใหม่ → เปิดโหมดเดิมให้ต่อ", "Hop, restart or reconnect: your mode continues")
toggle(P_Set, "AutoRejoin", "กลับเข้าเกมเองเมื่อหลุด / โดนเตะ", "Auto Rejoin When Disconnected", "เฉพาะตอนเปิดโหมดฟาร์ม · โดนเตะซ้ำ 3 ครั้งใน 1 ชม. จะหยุดเอง", "Only while farming · stops after 3 kicks in an hour")
toggle(P_Set, "AntiAFK", "กัน AFK", "Anti-AFK", "กันโดนเตะ/ย้ายเซิร์ฟเพราะ AFK", "Prevent idle kick/hop")
do
local P = FX.P_Contact
local hero = card(P, 214)
local img = FX.logo()
local ring = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 92), Size = UDim2.fromOffset(150, 150),
BackgroundTransparency = 1 }, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
ring.Parent = hero
local rs = stroke(T.Gold, 2, 0.35)
rs.Parent = ring
local rg = new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 1),
NumberSequenceKeypoint.new(1, 0) }) })
rg.Parent = rs
FX.tw(rg, 4, { Rotation = 360 }, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false)
if img then
local big = new("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 92), Size = UDim2.fromOffset(170, 150),
BackgroundTransparency = 1, Image = img, ScaleType = Enum.ScaleType.Fit })
big.Parent = hero
local bs = new("UIScale", { Scale = 1 })
bs.Parent = big
FX.tw(bs, 2, { Scale = 1.06 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
FX.tw(big, 2.6, { Position = UDim2.new(0.5, 0, 0, 86) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
end
local nm = T2(new("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.new(1, -20, 0, 26),
BackgroundTransparency = 1, TextColor3 = T.White, TextSize = 20, Font = F_BLACK, Parent = hero }),
"SpaceXnet · ผู้สร้าง shawtyX", "SpaceXnet · creator of shawtyX")
FX.shimmer(nm, 3)
sectionLabel(P, "ช่องทางติดต่อ", "GET IN TOUCH")
actionButton(P, "Discord", "Discord", "discord.gg/867j76rxUu · แจ้งบัค / ขอฟีเจอร์ / อัปเดต",
"discord.gg/867j76rxUu · bugs / requests / updates", "คัดลอกลิงก์", "COPY LINK", function()
if FX.copyLink() then
notify(L("คัดลอกลิงก์ Discord แล้ว · วางในเบราว์เซอร์ได้เลย", "Discord link copied · paste it in your browser"))
else
notify(L("คัดลอกไม่ได้ · กดค้างที่ลิงก์ด้านล่างแล้วคัดลอกเอง", "Can't copy · select the link below"))
end
end)
local lc = card(P, 52)
local box = new("TextBox", { Size = UDim2.new(1, -28, 1, -16), Position = UDim2.fromOffset(14, 8), BackgroundColor3 = T.Bg,
Text = FX.DISCORD, TextColor3 = T.GoldLight, TextSize = 15, Font = F_BOLD, ClearTextOnFocus = false, TextEditable = false,
TextXAlignment = Enum.TextXAlignment.Center }, { corner(8), stroke(T.GoldDark, 1, 0.3) })
box.Parent = lc
textCard(P, "• Roblox เปิดลิงก์ให้ไม่ได้ → กดคัดลอก แล้ววางในเบราว์เซอร์/แอป Discord\n• ปุ่ม 💬 มุมขวาบนก็คัดลอกลิงก์ได้เหมือนกัน",
"• Roblox can't open links → copy it, then paste into your browser / Discord app\n• The 💬 button (top right) copies the link too")
end
setLang = function(lang)
Cfg.Lang = lang
Cfg.LangIdx = langIdx[lang]
langBtn.Text = lang == "en" and "EN" or "TH"
applyLang()
paintToggles()
if BookAPI.refresh then pcall(BookAPI.refresh) end
notify(L("เปลี่ยนเป็นภาษาไทย", "Language: English"))
end
if Cfg._loaded then
if Cfg.Lang == "en" then pcall(setLang, "en") end
for k, fn in pairs(Perf) do if Cfg[k] then pcall(fn, true) end end
if Cfg.FpsCap ~= 60 then pcall(applyFpsCap, Cfg.FpsCap) end
paintToggles()
end
table.insert(Threads, task.spawn(function()
if not writefile then return end
local last = Cfg._snap()
while Alive do
task.wait(2)
if not Alive then break end
local s = Cfg._snap()
if s and s ~= last then last = s; pcall(writefile, Cfg._SaveFile, s) end
end
end))
actionButton(P_Set, "ล้างการตั้งค่าที่บันทึก", "Reset Saved Settings", "ลบไฟล์ตั้งค่า · เปิดครั้งหน้าใช้ค่าเริ่มต้น", "Delete the settings file · defaults next launch",
"ล้าง", "RESET", function()
if delfile and isfile and isfile(Cfg._SaveFile) then pcall(delfile, Cfg._SaveFile)
elseif writefile then pcall(writefile, Cfg._SaveFile, "{}") end
notify(L("ล้างแล้ว · เปิดสคริปต์ใหม่เพื่อใช้ค่าเริ่มต้น", "Cleared · relaunch to use defaults"))
end)
do
local ok, err = pcall(Cfg._buildAI, { T = T, FX = FX, new = new, corner = corner, stroke = stroke, L = L, gui = gui, MED = F_MED, BOLD = F_BOLD, BLACK = F_BLACK,
notify = notify, stopMode = stopMode, VER = "v6.26", GUIDE = GUIDE,
pages = { [P_Home] = "🏠 หน้าหลัก", [P_Fish] = "🎣 ตกปลา", [P_Crab] = "🦀 ไซปู", [P_Orch] = "🍈 สวนผลไม้", [P_Rubber] = "🌳 กรีดยาง", [P_Spear] = "🔱 ยิงฉมวก", [P_Raft] = "🌱 แพ & สวนผัก", [P_Reward] = "🎁 รางวัล", [P_Set] = "⚙ ตั้งค่า" },
setToggle = function(key, v)
Cfg[key] = v
if table.find(MAIN_MODES, key) then
if v then for _, k in ipairs(MAIN_MODES) do if k ~= key and Cfg[k] then Cfg[k] = false; stopMode(k) end end else stopMode(key) end
end
if onToggle[key] then pcall(onToggle[key], v) end
paintToggles()
end })
if not ok then Cfg._aiErr = tostring(err) end
table.insert(renders, function() if Cfg._AI.relang then Cfg._AI.relang() end end)
end
selectTab("home")
Main.Size = UDim2.fromOffset(WIN_W, 0)
FX.fit()
FX.center()
UIScaleObj.Scale = FX.scale * 0.82
FX.tw(Main, 0.75, { Size = UDim2.fromOffset(WIN_W, WIN_H) }, Enum.EasingStyle.Back)
FX.tw(UIScaleObj, 0.75, { Scale = FX.scale }, Enum.EasingStyle.Back)
do
local i = 0
for _, b in ipairs(SideBar:GetChildren()) do
if b:IsA("TextButton") then
i += 1
b.TextTransparency = 1
task.delay(0.25 + i * 0.06, function()
if b.Parent then FX.tw(b, 0.4, { TextTransparency = 0 }) end
end)
end
end
end
FX.notice = function()
if FX.noticeWin then return end
local W, H = 392, 420
local win = new("Frame", { Name = "Notice", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(W, H),
BackgroundColor3 = T.Bg, BorderSizePixel = 0, Active = true, ZIndex = 90 }, { corner(16), stroke(T.Gold, 2, 0.05) })
FX.noticeWin = win
local sc = new("UIScale", { Scale = 0.8 })
sc.Parent = win
local function text(size, pos, col, ts, font, z)
return new("TextLabel", { Size = size, Position = pos, BackgroundTransparency = 1, TextColor3 = col, TextSize = ts, Font = font, TextWrapped = true, ZIndex = z or 91, Parent = win })
end
text(UDim2.new(1, -40, 0, 34), UDim2.fromOffset(20, 14), T.White, 28, F_BOLD).Text = "📢"
local title = text(UDim2.new(1, -40, 0, 28), UDim2.fromOffset(20, 50), T.GoldLight, 20, F_BLACK)
local body = text(UDim2.new(1, -44, 0, 268), UDim2.fromOffset(22, 84), T.Gray, 15, F_MED)
body.TextXAlignment, body.TextYAlignment, body.LineHeight = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, 1.15
local function button(x, w, bg, col)
local b = new("TextButton", { Size = UDim2.fromOffset(w, 42), Position = UDim2.fromOffset(x, H - 58), BackgroundColor3 = bg, TextColor3 = col, TextSize = 15, Font = F_BOLD,
AutoButtonColor = true, BorderSizePixel = 0, ZIndex = 92, Parent = win }, { corner(10), stroke(T.Gold, 1, 0.35) })
return b
end
local copy = button(20, 170, T.Card, T.GoldLight)
local ok = button(202, 170, T.Gold, T.Bg)
local function paint()
if not win.Parent then return end
title.Text = L("หยุดพัฒนาเวอร์ชันฟรีแล้ว", "Free version discontinued")
body.Text = L("สคริปต์ฟรีของแมพ Native Southerner หยุดพัฒนาแล้ว\n\n🔥 กำลังจะไปทำเวอร์ชันขาย ดีกว่าของฟรีแน่นอน ติดตามได้ที่ Discord\n\n• ตัวฟรียังใช้ฟรีได้เหมือนเดิม\n• อาจมีอัปเดตเล็กน้อยให้บ้าง ไม่มีกำหนด\n• ถ้าเกมอัปเดต บางฟังก์ชันอาจใช้ไม่ได้\n• เสี่ยงโดนเตะหรือโดนแบน แนะนำใช้ไอดีสำรอง\n\nขอบคุณทุกคนที่ใช้งานครับ",
"Active development of this free Native Southerner script has ended.\n\n🔥 A paid version is next, and it will be better than the free one. Follow our Discord for news\n\n• You can still use this one for free\n• Small updates may come, with no schedule\n• Some features may break when the game updates\n• Kick/ban risk: use an alt account\n\nThank you for using it!")
copy.Text, ok.Text = L("คัดลอกลิงก์ Discord", "Copy Discord link"), L("เข้าใจแล้ว", "Got it")
end
table.insert(renders, paint)
copy.MouseButton1Click:Connect(function()
copy.Text = FX.copyLink() and L("คัดลอกแล้ว ✓", "Copied ✓") or "discord.gg/867j76rxUu"
end)
ok.MouseButton1Click:Connect(function() win:Destroy() end)
win.Parent = gui
paint()
local a = FX.avail()
FX.tw(sc, 0.5, { Scale = math.min(1, (a.X - 16) / W, (a.Y - 12) / H) }, Enum.EasingStyle.Back)
end
task.delay(0.6, function()
if not Alive then return end
for _, k in ipairs(MAIN_MODES) do if Cfg[k] then return end end
local ok, err = pcall(FX.notice)
if not ok then dbg("notice", "ERROR " .. tostring(err)) end
end)
task.delay(0.8, function() if Alive then notify(L("ยินดีต้อนรับสู่ shawtyX Premium", "Welcome to shawtyX Premium")) end end)
local lastLogged = nil
setStatus = function(s)
statusText = s
if s ~= lastLogged then
lastLogged = s
if Cfg._stAdd then pcall(Cfg._stAdd, s) end
if appendfile then
pcall(appendfile, "shawtyX_log.txt", os.date("%H:%M:%S") .. "  " .. tostring(s) .. "\n")
end
end
end
pcall(function()
if not (isfile and readfile and writefile and isfile("shawtyX_log.txt")) then return end
local p = isfile("shawtyX_log_prev.txt") and readfile("shawtyX_log_prev.txt") or ""
writefile("shawtyX_log_prev.txt", (p .. "\n--- " .. os.date("%m-%d %H:%M:%S") .. "\n" .. readfile("shawtyX_log.txt")):sub(-200000))
end)
pcall(function() if writefile then writefile("shawtyX_log.txt", os.date("%H:%M:%S") .. "  === shawtyX loaded ===\n") end end)
local function fmtMoney(n)
local s = tostring(math.floor(n))
local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
return "฿" .. (out:gsub("^,", ""))
end
table.insert(Threads, task.spawn(function()
while Alive do
local cur, max = tonumber(LP:GetAttribute("BucketCount")), tonumber(LP:GetAttribute("BucketCap"))
if cur and max and max > 0 then
local r = math.clamp(cur / max, 0, 1)
local full = cur >= max
FishCount.Text = string.format("%d / %d", cur, max)
tween(ProgFill, 0.3, { Size = UDim2.fromScale(r, 1) })
FishCount.TextColor3 = full and T.Red or T.GoldLight
ProgFill.BackgroundColor3 = full and T.Red or T.White
else
FishCount.Text = "- / -"
end
local mtxt = fmtMoney(money())
if MoneyLbl.Text ~= mtxt then
if MoneyLbl.Text ~= "฿0" then
FX.moneyScale.Scale = 1.25
FX.tw(FX.moneyScale, 0.6, { Scale = 1 }, Enum.EasingStyle.Elastic)
end
MoneyLbl.Text = mtxt
end
local stxt = L("สถานะ: ", "Status: ") .. trStatus(statusText)
if StatusLine.Text ~= stxt then
StatusLine.Text = stxt
StatusLine.TextTransparency = 0.8
FX.tw(StatusLine, 0.5, { TextTransparency = 0 })
end
local ph = Cfg._VH and Cfg._VH.perHour()
local boatNow = Cfg._VH and Cfg._VH.myBoat()
StatsText.Text = (ph and (L("💵 รายได้จริง ~", "💵 Real income ~") .. fmtMoney(ph) .. L("/ชม.", "/hr")) or L("💵 รายได้/ชม. จะขึ้นหลังฟาร์ม 1 นาที", "💵 Income/hr shows after 1 min of farming"))
.. (boatNow and (L("    🚤 ลังเรือ ", "    🚤 Boat crate ") .. tostring(boatNow:GetAttribute("CrateFish") or 0) .. "/" .. tostring(boatNow:GetAttribute("CrateCap") or "?")
.. L("  น้ำมัน ", "  fuel ") .. math.floor(Cfg._VH.fuelShare(boatNow) * 100) .. "%") or "") .. "\n" .. L(
("🎣 ปลา %d (หลุด %d · หายาก %d)    🔱 ฉมวก %d    💰 ขาย %d รอบ\n🦀 กู้ไซ %d    ปูในกระเป๋า %s/%s    เหยื่อ %s\n🍈 ผลไม้ %d    🥛 น้ำยาง %d    🌳 กรีด %d%s\n🌱 เก็บผัก %d    🐟 ให้อาหาร %d    ⬆ อัปแพ %d\n🎁 รับรางวัล %d    🔄 จุติ %d    แพ Lv%s"),
("🎣 Fish %d (lost %d · great %d)    🔱 Spear %d    💰 Sales %d\n🦀 Pulls %d    Crab bag %s/%s    Bait %s\n🍈 Fruit %d    🥛 Latex %d    🌳 Taps %d%s\n🌱 Harvest %d    🐟 Fed %d    ⬆ Upgrades %d\n🎁 Claims %d    🔄 Rebirths %d    Raft Lv%s")
):format(
Stats.caught, Stats.lost, Stats.great, Stats.spear, Stats.sold,
Stats.crabPulls, tostring(LP:GetAttribute("CrabBagCount") or "-"), tostring(LP:GetAttribute("CrabBagCap") or "-"),
tostring(LP:GetAttribute("BaitChunk") or "-"),
Stats.fruit, Stats.latex, Stats.taps, onShift() and L(" (ในกะ)", " (on shift)") or "",
Stats.harvest, Stats.fed, Stats.upgrades, Stats.claims, Stats.rebirth, tostring(LP:GetAttribute("RaftLevel") or "-"))
task.wait(0.3)
end
end))
track(LP.Idled:Connect(function()
if not Cfg.AntiAFK or not VirtualUser then return end
pcall(function()
VirtualUser:Button2Down(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
task.wait(1)
VirtualUser:Button2Up(Vector2.new(0, 0), workspace.CurrentCamera.CFrame)
end)
end))
stopAll = function()
if not Alive then return end
if genv.NS_Replacing then
for _, k in ipairs(MAIN_MODES) do if Cfg[k] then genv.NS_Resume = { k = k, t = os.clock() } end end
elseif Cfg._RJ then pcall(Cfg._RJ.stop) end
pcall(restoreAllPerf)
pcall(setRunSpeed, false)
pcall(restoreGhost)
pcall(function() Cfg._VH.release() end)
Alive = false
for k in pairs(Cfg) do if type(Cfg[k]) == "boolean" then Cfg[k] = false end end
hoverPos = nil
local me = coroutine.running()
for _, th in ipairs(Threads) do if th ~= me then pcall(task.cancel, th) end end
for _, c in ipairs(Conns) do pcall(function() c:Disconnect() end) end
table.clear(Conns)
if CurCast and RE.CancelCast then task.spawn(call, RE.CancelCast) end
if Charging then pcall(function() RE.FishCharge:FireServer(false) end) end
if Tapping then pcall(function() RE.RubberJobEvent:FireServer("TapCancel") end) end
if Cutting and RE.CancelCut then task.spawn(call, RE.CancelCut) end
if Pulling and RE.TrapCancelPull then task.spawn(call, RE.TrapCancelPull, Pulling) end
Charging, CurCast, Tapping, Cutting, Pulling = false, nil, false, false, nil
pcall(stopWalking)
pcall(function()
FX.tw(UIScaleObj, 0.35, { Scale = FX.scale * 0.8 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
FX.tw(Main, 0.35, { Size = UDim2.fromOffset(WIN_W, 0) }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
end)
task.delay(0.4, function() pcall(function() gui:Destroy() end) end)
if genv.NS_AF_Stop == stopAll then genv.NS_AF_Stop = nil end
end
genv.NS_AF_Stop = stopAll
if readfile and loadstring and genv.NS_DevLoaderId == nil then
table.insert(Threads, task.spawn(function()
local okR, base = pcall(readfile, "AutoFarm_shawtyX.lua")
if not okR or type(base) ~= "string" then return end
while Alive do
task.wait(2)
local ok2, src = pcall(readfile, "AutoFarm_shawtyX.lua")
if Alive and ok2 and type(src) == "string" and src ~= base then
base = src
local fn, err = loadstring(src, "=AutoFarm_shawtyX")
if fn then
for _, k in ipairs(MAIN_MODES) do if Cfg[k] then genv.NS_Resume = { k = k, t = os.clock() } end end
if appendfile then pcall(appendfile, "shawtyX_log.txt", os.date("%H:%M:%S") .. "  [reload] new version found, reloading\n") end
task.spawn(function()
local okRun, e = xpcall(fn, debug.traceback)
if not okRun and appendfile then
pcall(appendfile, "shawtyX_log.txt", os.date("%H:%M:%S") .. "  [reload] RUNTIME ERROR: " .. tostring(e) .. "\n")
end
end)
return
elseif appendfile then
pcall(appendfile, "shawtyX_log.txt", os.date("%H:%M:%S") .. "  [reload] COMPILE ERROR: " .. tostring(err) .. "\n")
end
end
end
end))
end
do
pcall(function()
if not (isfile and readfile and isfile("shawtyX_resume.json")) then return end
local d = game:GetService("HttpService"):JSONDecode(readfile("shawtyX_resume.json"))
if delfile then delfile("shawtyX_resume.json") else writefile("shawtyX_resume.json", "{}") end
if type(d) == "table" and d.job and os.time() - (tonumber(d.t) or 0) < 300 then
Cfg._hopQuiet = os.clock() + 45
task.delay(5, function()
Cfg._hopLog("arrive", { same = d.job == game.JobId, job = game.JobId:sub(1, 8), want = d.n, got = #Players:GetPlayers() - 1 })
end)
end
if type(d) == "table" and d.mode and table.find(MAIN_MODES, d.mode) and os.time() - (tonumber(d.t) or 0) < 300 then
Cfg[d.mode] = true; paintToggles()
setStatus("ย้ายเซิร์ฟแล้ว ทำโหมดเดิมต่อ")
end
end)
end
pcall(Cfg._RJ.apply)
do
local rs = genv.NS_Resume
genv.NS_Resume = nil
if type(rs) == "table" and table.find(MAIN_MODES, rs.k) and os.clock() - rs.t < 20 then Cfg[rs.k] = true; paintToggles() end
end
table.insert(Threads, task.spawn(function()
while Alive do
local fn
if Cfg.AutoFish then fn = fishOnce
elseif Cfg.AutoCrab then fn = crabOnce
elseif Cfg.AutoOrchard then fn = orchardOnce
elseif Cfg.AutoLatex then fn = latexOnce
elseif Cfg.AutoRubber then fn = rubberOnce
elseif Cfg.AutoSea then fn = Cfg._VH.seaOnce
elseif Cfg.AutoDurian then fn = Cfg._VH.durianOnce
elseif Cfg.AutoSpear then fn = spearOnce end
if Cfg._onBoat and not (Cfg.AutoSea or Cfg.AutoDurian) then Cfg._VH.release(); Cfg._onBoat = false end
if not onShift() then runSideTasks() end
if fn then
local ok, err = pcall(fn)
if not ok then
setStatus("error: " .. tostring(err))
resetCast(); cancelTap(); cancelCut(); setRunSpeed(false)
if Cfg._onBoat then Cfg._VH.release() else goSafe() end
sleep(1)
end
task.wait(0.05)
else
if hoverPos then goSafe() end
if Cfg.AutoSell and needSell() then lastSellTry = os.clock(); pcall(sellFishTrip) end
task.wait(0.3)
end
end
end))
track(LP.CharacterAdded:Connect(function(c)
resetCast()
Tapping, Cutting, Pulling, hoverPos = false, false, nil, nil
traveling, origWalkSpeed = false, nil
walkingNow, AbortMove, Fleeing, Charging = false, false, false, false
Cfg._moveBusy = false
if Cfg._VH then Cfg._VH.release(); Cfg._VH.spot = nil; Cfg._VH.hp = nil; Cfg._VH.hurtAt = nil end
LastSafeCF = nil
table.clear(ghostSaved)
table.clear(BiteFor); table.clear(EndFor)
pcall(function() c:WaitForChild("HumanoidRootPart", 10) end)
setStatus("เกิดใหม่ รอโหลดตัวละคร...")
end))
end
BuildUI()
