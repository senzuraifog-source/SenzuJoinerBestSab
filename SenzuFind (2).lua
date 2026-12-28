--[[ SENZU FIND 1.2 pro Steal a Brainrot (Delta na mobilu, funguje i v Xenu)

     Malinké okno s jedním tlačítkem. Posuvníkem nastavíš, kolik má brainrot aspoň stát nebo vydělávat (na číslo jde
     i klepnout a napsat vlastní, třeba 25B), a dáš FIND BRAINROT. Skript pak sám střídá servery a každý vyhodnotí hned
     po připojení, dokud takového brainrota u někoho v základně nenajde.

     Jakmile ho najde, zastaví, ukáže ti ho i se jménem, dá ti do ruky létací gear, když nějaký máš, a šipkami ve hře tě
     vede nejkratší cestou až k němu, do správné základny i patra. Doletět tam a vzít si ho už musíš ty. Zámeček na
     kapsli říká, jestli je základna otevřená, nebo za kolik vteřin se otevře; červené šipky vedou za zavřené dveře.

     ABY SE ZAPÍNAL VŽDYCKY SÁM: dej tenhle soubor do složky Delta/Autoexecute (starou verzi z ní smaž) a v nastavení
     Delty zapni Auto Execute. Pustí se při každém připojení do hry, i když Roblox vypneš a znovu zapneš, a rozdělané
     hledání pokračuje. Mezi servery si schválně nechává asi 20 vteřin, rychleji Roblox po chvíli přestane pouštět.

     Okno se dá prstem odtáhnout. Klepnutím na fazoli se schová a zase otevře. Když fazoli vteřinu podržíš, zkopíruje se
     záznam, co skript dělal: hodí se, kdyby něco zlobilo. ]]

-- Celý program jako text, aby ho executor mohl po přepnutí serveru pustit znovu.
local SOURCE = [====[
local env = type(getgenv) == "function" and getgenv() or _G
local hub = env.SenzuFind
local VERSION = "1.2"

--[[ Pojistka proti dvojímu spuštění: po přepnutí serveru může skript pustit složka Autoexecute i fronta, stačí jednou.
     Když ho pustí hráč, nový vždycky nahradí starý, leda by ten starý právě naskočil a jeho okno už bylo vidět.
     auto = nepustil ho hráč, ale fronta nebo složka Autoexecute (ta spouští hned po připojení). ]]
local auto = hub.fromQueue ~= nil or not game:IsLoaded() or time() < 12
local previous = hub.instance
if previous and previous.alive then
	local age = os.clock() - (tonumber(previous.started) or 0)
	local enough = auto and (previous.ready and 120 or 20) or previous.ready and 6 or 0
	if previous.game == game and (tonumber(previous.version) or 0) >= tonumber(VERSION) and age < enough then
		return
	end
	previous.alive = false
	pcall(previous.destroy)
end
local me = { alive = true, started = os.clock(), game = game, version = VERSION, turn = 0, failed = {}, auto = auto, how = hub.fromQueue or "slozka nebo rucne" }
hub.instance, hub.fromQueue = me, nil

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local TextService = game:GetService("TextService")
local TeleportService = game:GetService("TeleportService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Údaje o hře, převzaté ze SenzuSteal 2.3 (změřeno 23. 12. 2026). Když hru předělají, mění se jen tahle tabulka.
local GAME = {
	Universe = 7709344486,
	RootPlace = 109983668079237,
	Plots = "Plots",
	Ask = "RequestData", -- funkce serveru, která vrátí obsah základny; volá ji při připojení i sama hra
	Cache = "CacheTable",
	Lists = { "AnimalList", "Animals" },
	Owner = "Owner",
	SleepyTrait = "Sleepy",
	LockEnd = "^BlockEndTime", -- čas serveru, kdy se dveře odemknou
	StreetX = -410, -- kde vede ulice; použije se, jen když základně chybí cedule
	Room = { a1 = -23.5, a2 = 21, b1 = -22, b2 = 22 }, -- vnitřek základny, když ho nejde změřit
	FreeFlight = "IgnoreAntiCheat", -- vlastnost předmětů, se kterými hra dovolí létat
	-- Létací geary od nejrychlejšího, jen písmena z názvu. Pořadí je podle žebříčku u7buy.com ze srpna 2026, "flyingbee" a
	-- "skeletondragon" v něm nejsou (jejich rychlost neznám), jména jsou z wiki hry.
	Flying = { "waverider", "santassleigh", "cupidswings", "witchsbroom", "witchbroom", "flyingbee", "skeletondragon", "flyingcarpet", "magiccarpet", "carpet" },
}
local FOLDER = "SenzuFind"
local LocalPlayer, STATE_FILES -- doplní se, až se hra ohlásí
local PRICE_FILE, LOG_FILE = FOLDER .. "/ceny.json", FOLDER .. "/zaznam.txt"
local SELF_FILE, NEXT_FILE = FOLDER .. "/program.lua", FOLDER .. "/dalsi.lua"
local STEPS = { price = { 1e6, 1e12 }, income = { 1e4, 1e11 } } -- rozsah posuvníku; napsat jde i víc
local LIMIT = 1e15

---------------------------------------------------------------- pomocné funkce
local UNITS = { "", "K", "M", "B", "T", "Qa" }
local AMOUNTS = { [""] = 1, K = 1e3, M = 1e6, B = 1e9, T = 1e12, QA = 1e15 }
local function money(n)
	local i = 1
	while n >= 1000 and i < #UNITS do
		n /= 1000
		i += 1
	end
	local step = n >= 100 and 1 or n >= 10 and 10 or 100
	local s = string.format("%.2f", math.floor(n * step + 1e-6) / step)
	return (string.gsub(string.gsub(s, "0+$", ""), "%.$", "")) .. UNITS[i]
end
local function plain(text)
	return (string.gsub(string.gsub(tostring(text), "<[^>]->", ""), "^%s*(.-)%s*$", "%1"))
end
-- "$25B", "2,5 b", "100M/s" i "1 000 000" → číslo
local function amount(text)
	text = string.gsub(string.gsub(plain(text), "[$%s]", ""), "/s$", "")
	local number, unit = string.match(text, "^([%d%.,]+)(%a*)$")
	local factor = AMOUNTS[string.upper(unit or "?")]
	if not factor then
		return nil
	end
	local groups = select(2, string.gsub(number, "[.,]", ""))
	if groups > 1 or groups == 1 and unit == "" and string.find(number, "^[1-9]%d*[.,]%d%d%d$") then
		number = string.gsub(number, "[.,]", "") -- tečky a čárky tu oddělují tisíce
	else
		number = string.gsub(number, ",", ".")
	end
	return tonumber(number) and tonumber(number) * factor or nil
end
local function plural(n, one, few, many)
	return n .. " " .. (n == 1 and one or n > 1 and n < 5 and few or many)
end

-- Spustí funkci s časovým limitem, aby zaseknutý požadavek nezastavil skript.
local function limited(seconds, fn, ...)
	local arguments, result = table.pack(...), nil
	local thread = task.spawn(function()
		result = table.pack(pcall(fn, table.unpack(arguments, 1, arguments.n)))
	end)
	local begin = os.clock()
	while not result and me.alive and os.clock() - begin < seconds do
		task.wait()
	end
	if not result then
		pcall(task.cancel, thread)
		return false, "timeout"
	end
	return table.unpack(result, 1, result.n)
end

-- Funkce Robloxu, které smí volat jen vlákno s jeho právy.
local function trusted(fn)
	return limited(6, function()
		if type(setthreadidentity) == "function" then
			setthreadidentity(8)
		end
		return fn()
	end)
end

local connections = {}
local function track(connection)
	connections[#connections + 1] = connection
	return connection
end

-- Kam jde kreslit. Bere se první místo, které je opravdu součástí běžící hry.
local function mount(screen)
	for round = 1, 2 do
		for _, place in ipairs({
			function()
				return gethui()
			end,
			function()
				return game:GetService("CoreGui")
			end,
			function()
				return Players.LocalPlayer:WaitForChild("PlayerGui", 5)
			end,
		}) do
			local ok = pcall(function()
				local parent = place()
				for _, child in ipairs(parent:GetChildren()) do
					if child ~= screen and child.Name == screen.Name and child:IsA("ScreenGui") then
						child:Destroy()
					end
				end
				screen.Parent = parent
			end)
			if ok and screen.Parent and (round == 2 or screen:IsDescendantOf(game)) then
				return true
			end
		end
	end
	return false
end

---------------------------------------------------------------- uložený stav (přežije přepnutí serveru i vypnutí hry)
local hasFiles = type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
if hasFiles and type(makefolder) == "function" then
	pcall(makefolder, FOLDER)
end
local function load(path)
	local ok, value = pcall(function()
		return isfile(path) and HttpService:JSONDecode(readfile(path))
	end)
	return ok and type(value) == "table" and value or nil
end
local function store(path, value)
	return hasFiles and pcall(function()
		writefile(path, HttpService:JSONEncode(value))
	end)
end
-- Stav se ukládá střídavě do dvou souborů. Kdyby se hra zavřela uprostřed zápisu, zůstane ten druhý celý.
local function newest()
	local a, b = hasFiles and load(STATE_FILES[1]), hasFiles and load(STATE_FILES[2])
	if a and b then
		return (tonumber(a.serial) or 0) >= (tonumber(b.serial) or 0) and a or b
	end
	return a or b or nil
end
local LAST_FILE, BOOT_FILE = FOLDER .. "/posledni.txt", FOLDER .. "/naskok.txt"
local function word(path) -- krátký text ze souboru
	local ok, text = pcall(function()
		return isfile(path) and readfile(path)
	end)
	return hasFiles and ok and type(text) == "string" and text or ""
end
local function filesOf(user)
	return { FOLDER .. "/stav_a_" .. user .. ".json", FOLDER .. "/stav_b_" .. user .. ".json" }
end

--[[ Čekání, až se hra ohlásí. Když to trvá, ukáže se malá kapsle, ať je vidět, že skript běží. Když se hra nenačte vůbec
     (Roblox ji nepustil nebo odpojil ještě při načítání) a mělo se hledat, zkusí se připojit znovu sám. ]]
do
	local screen, label
	local function say(text)
		if not screen then
			screen, label = Instance.new("ScreenGui"), Instance.new("TextLabel")
			screen.Name, screen.DisplayOrder, screen.ResetOnSpawn, screen.IgnoreGuiInset = FOLDER .. "Start", 10002, false, true
			label.AnchorPoint, label.Position, label.Size = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 14), UDim2.fromOffset(230, 30)
			label.BackgroundColor3, label.BackgroundTransparency, label.BorderSizePixel = Color3.fromRGB(20, 48, 38), 0.06, 0
			label.Font, label.TextSize, label.TextColor3 = Enum.Font.GothamMedium, 13, Color3.fromRGB(246, 253, 240)
			local corner, edge = Instance.new("UICorner"), Instance.new("UIStroke")
			corner.CornerRadius, corner.Parent = UDim.new(0, 15), label
			edge.Color, edge.Transparency, edge.Thickness, edge.ApplyStrokeMode, edge.Parent = Color3.fromRGB(190, 255, 214), 0.5, 1.2, Enum.ApplyStrokeMode.Border, label
			label.Parent = screen
			mount(screen)
		end
		label.Text = text
	end
	local tries = 0
	while me.alive and not (Players.LocalPlayer and game.GameId ~= 0 and game.JobId ~= "") do
		local waited = os.clock() - me.started
		if waited > (me.auto and 6 or 1) and (game.PlaceId ~= 0 or not me.auto) then
			local ok, text = trusted(function()
				return GuiService:GetErrorMessage()
			end)
			local broken = ok and type(text) == "string" and text ~= ""
			local left = (broken and 25 or 60) * (tries + 1) - waited
			say(broken and "Roblox hru nepustil, znovu za " .. math.max(0, math.ceil(left)) .. " s" or "čekám, až se hra načte, " .. math.floor(waited) .. " s")
			if left < 0 then
				tries += 1
				local user = word(LAST_FILE)
				STATE_FILES = filesOf(user)
				local stored = string.find(user, "^%d+$") and newest()
				if stored and stored.on then
					trusted(function()
						game:GetService("ExperienceService"):LaunchExperience({ placeId = GAME.RootPlace })
						if UserInputService.TouchEnabled then
							task.wait(1.5)
							game:Shutdown()
						end
					end)
				end
			end
			task.wait(0.25)
		end
		task.wait()
	end
	if screen then
		screen:Destroy()
	end
	if not me.alive then
		return
	end
	LocalPlayer = Players.LocalPlayer
	STATE_FILES = filesOf(LocalPlayer.UserId)
	if hasFiles then
		pcall(writefile, LAST_FILE, tostring(LocalPlayer.UserId))
	end
end

local S = {
	on = false, -- hledá se? Zůstane zapnuté, i když se hra zavře, takže se po zapnutí pokračuje.
	kind = "price", -- podle čeho vybírá: price = cena, income = výdělek za vteřinu
	min = { price = 1e10, income = 1e8 },
	checked = 0, -- kolik serverů prošlo tohle hledání
	times = {}, -- kdy byl zkontrolovaný který server, kvůli rychlosti
	visited = {},
	stat = {}, -- způsob přepnutí = { kolikrát se použil, kolikrát po něm už hra sama nenaskočila }
	off = {}, -- způsob přepnutí = { do kdy ho nezkoušet, kolikrát už za sebou nešel }
	usual = {}, -- způsob přepnutí = kolik vteřin obvykle trvá
	gap = 20, -- nejmíň kolik vteřin je mezi dvěma přepnutími; skript se to učí podle toho, co Roblox snese
	floor = 18, -- pod tolik už se nezrychluje
	hopAt = 0, -- kdy se naposledy přepínalo
	rest = 0, -- do kdy se má počkat, protože Roblox brzdil
	good = 0, -- kolik přepnutí za sebou vyšlo
	breaks = 0, -- kolikrát za sebou hra po přepnutí nenaskočila
	repeats = 0,
	mute = 0,
	starts = 0,
	serial = 0,
	v = VERSION,
}
do
	local stored, now = newest() or {}, os.time()
	for key, value in pairs(stored) do
		if type(S[key]) == "table" and type(value) == "table" and next(S[key]) ~= nil then
			for name, item in pairs(value) do
				if type(S[key][name]) == type(item) then
					S[key][name] = item
				end
			end
		elseif S[key] == nil or type(S[key]) == type(value) then
			S[key] = value
		end
	end
	if S.kind ~= "income" then
		S.kind = "price"
	end
	if stored.serial and (tonumber(stored.v) or 1) < 1.1 then
		--[[ Verze 1.0 přepínala rychleji, než Roblox snese, a po pár serverech skončila. Z jejích údajů je vidět, jakým
		     tempem jela a co tu fungovalo: nová začne pomaleji a tím, co ještě nezklamalo. ]]
		local times, wins = type(stored.times) == "table" and stored.times or {}, type(stored.wins) == "table" and stored.wins or {}
		local pace = #times > 2 and (tonumber(times[#times]) - tonumber(times[1])) / (#times - 1) or 9
		S.gap, S.visited, S.times = math.clamp(pace * 1.7, 20, 40), {}, {}
		for plan, broke in pairs({ zmena = 1, hra = 0.5 }) do -- na žádost jako z aplikace je větší spoleh, jezdil tak i SenzuSteal
			local won = tonumber(wins[plan]) or 0
			S.stat[plan] = won > 0 and { 6, broke } or nil
			S.off[plan] = won < 0 and { now + 86400, 1 } or nil
		end
		S.wins, S.list, S.resume, S.servers, S.listed = nil, nil, nil, nil, nil
	end
	S.v, S.xray, S.dockSide, S.dockY = VERSION, nil, nil, nil -- ikonky z verze 1.1 už tu nejsou
	for id, at in pairs(S.visited) do
		if now - (tonumber(at) or 0) > 900 then
			S.visited[id] = nil
		end
	end
	S.gap, S.floor = math.clamp(S.gap, 18, 120), math.clamp(S.floor, 18, 60)
	S.hopAt, S.rest = math.min(S.hopAt, now), math.min(S.rest, now + 300) -- kdyby někdo přetočil hodiny

	--[[ Jak dopadlo poslední přepnutí? Když se skript na jiném serveru objevil tak rychle jako obvykle, vyšlo. Když to
	     trvalo o hodně déle, hra už sama nenaskočila a hráč ji musel otevřít: příště se jede pomaleji a radši jinak. ]]
	local resume = type(S.resume) == "table" and tonumber(S.resume.at) and S.resume or nil
	S.resume = nil
	if game.GameId ~= GAME.Universe and me.auto and not (S.on and resume and now - resume.at < 90) then
		me.alive = false -- hraje se jiná hra, skript se do ní neplete; hledání zůstane zapnuté na příště
		return
	end
	if resume and resume.plan and resume.from ~= game.JobId then
		local plan, took = tostring(resume.plan), now - resume.at
		local stat = type(S.stat[plan]) == "table" and S.stat[plan] or { 0, 0 }
		local usual = tonumber(S.usual[plan]) or 20
		S.stat[plan] = stat
		if plan == "seznam" and resume.to ~= game.JobId then
			S.off.seznam = { now + 7 * 86400, 1 } -- na přesný server mě Roblox nepustil, tudy cesta nevede
		end
		if took <= math.clamp(usual * 2 + 12, 30, 80) then
			me.after = "vyslo " .. plan .. " za " .. took .. " s"
			S.usual[plan] = usual * 0.7 + took * 0.3
			stat[1] += 1
			S.off[plan], S.breaks, S.good = plan == "seznam" and S.off.seznam or nil, 0, S.good + 1
			if S.good % 20 == 0 then
				S.gap = math.max(S.floor, S.gap * 0.93) -- dlouho to jde, zkusí se o kousek rychleji
			end
		elseif took < 7200 then
			me.after = "nevyslo " .. plan .. ", hra nenaskocila " .. took .. " s"
			stat[1], stat[2] = stat[1] + 1, stat[2] + 1
			S.breaks, S.good = S.breaks + 1, 0
			S.floor = math.min(S.gap * 1.3, 60)
			S.gap = math.clamp(S.gap * 1.8, 30, 120)
			S.rest = now + math.min(15 * 2 ^ S.breaks, 240)
		end
		if stat[1] > 40 then
			stat[1], stat[2] = stat[1] / 2, stat[2] / 2 -- co bylo dávno, váží míň
		end
		S.repeats = S.visited[game.JobId] ~= nil and resume.to ~= game.JobId and S.repeats + 1 or 0
		S.trap = S.repeats >= 3 and now or S.trap -- Roblox vrací pořád tytéž servery, na půl hodiny se vybírá ze seznamu
	end
	S.live = game.JobId -- podle toho pozná kopie na minulém serveru, že má skončit
	S.starts += 1
	S.folder = S.folder or me.how ~= "fronta" and (not game:IsLoaded() or time() < 6) or nil -- složka Autoexecute funguje, není potřeba ji připomínat
end
local function save()
	S.seen, S.serial = os.time(), S.serial + 1
	return store(STATE_FILES[S.serial % 2 + 1], S)
end

--[[ Kdyby něco navíc (vlastní zvuky, náhledy) na některém telefonu shazovalo hru hned po spuštění, skript by nikdy
     nenaskočil. Proto si píše, jestli start doběhl; když dvakrát za sebou ne, pustí se příště bez ozdob. ]]
local function landed(count)
	if hasFiles then
		pcall(writefile, BOOT_FILE, tostring(count))
	end
end
me.plain = (tonumber(word(BOOT_FILE)) or 0) >= 2
landed((tonumber(word(BOOT_FILE)) or 0) + 1)

-- Záznam jen do souboru v zařízení, nikam se neposílá: co skript dělal, kdyby něco zlobilo.
local Log = {}
pcall(function()
	for line in string.gmatch(hasFiles and isfile(LOG_FILE) and readfile(LOG_FILE) or "", "[^\n]+") do
		Log[#Log + 1] = line
	end
end)
local function note(...)
	local parts = { os.date("%d.%m. %H:%M:%S") }
	for _, value in ipairs({ ... }) do
		parts[#parts + 1] = string.sub(tostring(value), 1, 200)
	end
	Log[#Log + 1] = table.concat(parts, " ")
	while #Log > 150 do
		table.remove(Log, 1)
	end
	if hasFiles then
		pcall(writefile, LOG_FILE, table.concat(Log, "\n"))
	end
end

--[[ Zařadí skript do fronty, ze které ho executor pustí na dalším serveru. Dělá to hned po spuštění, protože hráče může
     na jiný server přesunout i sama hra. Po úplném vypnutí hry fronta neplatí, tam ho pouští složka Autoexecute. ]]
local queueFn = type(queue_on_teleport) == "function" and queue_on_teleport or type(queueonteleport) == "function" and queueonteleport or nil
local NEXT = [[
local env = type(getgenv) == "function" and getgenv() or _G
env.SenzuFind = env.SenzuFind or {}
local hub, began = env.SenzuFind, os.clock()
while (game.JobId == "" or game.GameId == 0) and os.clock() - began < 25 do
	task.wait()
end
local job, from = game.JobId, FROM
if job == "" or job == from then -- tohle ještě není další server, zařadí se znovu
	hub.requeued = (hub.requeued or 0) + 1
	local queue = type(queue_on_teleport) == "function" and queue_on_teleport or queueonteleport
	if hub.requeued <= 2 and type(queue) == "function" then
		queue(LINE)
	end
	return
end
local old = hub.instance
if old and old.alive and old.game == game then
	return -- pustila ho už složka Autoexecute
end
hub.source, hub.fromQueue = readfile(SELF), "fronta"
loadstring(hub.source, "=SenzuFind")()
]]
local function arm()
	if hub.armed == game.JobId or type(hub.source) ~= "string" or not hasFiles then
		return
	end
	if hub.stored ~= hub.source then
		local ok, same = pcall(function()
			return isfile(SELF_FILE) and readfile(SELF_FILE) == hub.source
		end)
		if ok and same or pcall(writefile, SELF_FILE, hub.source) then
			hub.stored = hub.source
		end
	end
	local line = "loadstring(readfile(" .. string.format("%q", NEXT_FILE) .. "), '=SenzuFind')()"
	local text = string.gsub(NEXT, "%u%u%u%u+", { FROM = string.format("%q", game.JobId), LINE = string.format("%q", line), SELF = string.format("%q", SELF_FILE) })
	if queueFn and hub.stored == hub.source and pcall(writefile, NEXT_FILE, text) then
		hub.armed = game.JobId
		pcall(queueFn, line)
	end
end

---------------------------------------------------------------- ceník hry
local prices -- { animals = { [Index] = { cena, výdělek, název } }, mutations = {}, traits = {} }

-- Najde v paměti tabulku s daným klíčem, která projde testem (jen Delta, Xeno tohle neumí).
local function findTable(key, test)
	local pools = {}
	if type(filtergc) == "function" then
		local ok, found = pcall(filtergc, "table", { Keys = { key } }, false)
		pools[1] = ok and type(found) == "table" and found or nil
	end
	if not pools[1] and type(getgc) == "function" then
		local ok, all = pcall(getgc, true)
		pools[1] = ok and type(all) == "table" and all or nil
	end
	for _, candidate in pairs(pools[1] or {}) do
		if type(candidate) == "table" and rawget(candidate, key) ~= nil and test(rawget(candidate, key)) then
			return candidate
		end
	end
	return nil
end

local function loadPrices(sample)
	local folder = ReplicatedStorage:FindFirstChild("Datas")
	local function module(name)
		local object = folder and folder:FindFirstChild(name)
		if not object then
			return nil
		end
		local ok, content = limited(4, require, object)
		if not (ok and type(content) == "table") and type(setthreadidentity) == "function" then
			ok, content = limited(4, function()
				setthreadidentity(2)
				return require(object)
			end)
		end
		return ok and type(content) == "table" and content or nil
	end
	local animals = module("Animals") or sample and findTable(sample, function(entry)
		return type(entry) == "table" and tonumber(rawget(entry, "Price")) ~= nil
	end)
	if not animals then
		return false
	end
	local result = { version = game.PlaceVersion, animals = {}, mutations = {}, traits = {} }
	for index, entry in pairs(animals) do
		if type(entry) == "table" and tonumber(entry.Price) then
			result.animals[tostring(index)] = { tonumber(entry.Price), tonumber(entry.Generation) or 0, plain(entry.DisplayName or index) }
		end
	end
	for index, entry in pairs(module("Mutations") or {}) do
		result.mutations[tostring(index)] = type(entry) == "table" and tonumber(entry.Modifier) or nil
	end
	for index, entry in pairs(module("Traits") or {}) do
		result.traits[tostring(index)] = type(entry) == "table" and tonumber(entry.MultiplierModifier) or nil
	end
	if next(result.animals) == nil then
		return false
	end
	prices = result
	store(PRICE_FILE, result)
	return true
end

---------------------------------------------------------------- čtení serveru
local function listOf(content)
	for _, key in ipairs(GAME.Lists) do
		local list = rawget(content, key)
		if type(list) == "table" then
			return list
		end
	end
	return {}
end

local function ownerOf(value)
	if typeof(value) == "Instance" then
		return value.Name
	elseif type(value) == "table" then
		return value.Name and tostring(value.Name) or value.UserId and tostring(value.UserId) or nil
	elseif type(value) == "number" then
		local player = Players:GetPlayerByUserId(value)
		return player and player.Name or tostring(value)
	end
	return type(value) == "string" and value ~= "" and value ~= "..." and value or nil
end

-- Názvy základen: podle mapy a podle kanálů, které k nim hra posílá. Kanály dorazí jako první.
local GUID = "^%x+%-%x+%-%x+%-%x+%-%x+$"
local function plotNames(channels)
	local names, known = {}, {}
	for _, folder in ipairs({ workspace:FindFirstChild(GAME.Plots) or false, channels or false }) do
		for _, child in ipairs(folder and folder:GetChildren() or {}) do
			if not known[child.Name] and string.find(child.Name, GUID) then
				known[child.Name] = true
				names[#names + 1] = child.Name
			end
		end
	end
	return names
end

-- Záložní čtení z paměti hry (jen Delta): živou tabulku základny drží posluchač jejího kanálu.
local function fromMemory(channels, bases)
	if not channels or type(getconnections) ~= "function" or type(debug.getupvalues) ~= "function" then
		return
	end
	for _, remote in ipairs(channels:GetChildren()) do
		if remote:IsA("RemoteEvent") and not bases[remote.Name] and string.find(remote.Name, GUID) then
			pcall(function()
				for _, connection in pairs(getconnections(remote.OnClientEvent)) do
					for _, value in pairs(debug.getupvalues(connection.Function)) do
						local cache = type(value) == "table" and rawget(value, GAME.Cache)
						if type(cache) == "table" and next(listOf(cache)) ~= nil then
							bases[remote.Name] = cache
							return
						end
					end
				end
			end)
		end
	end
end

-- Kde cedulka visí: díl nebo úchyt, ke kterému patří.
local function placeOf(object)
	local holder = object:FindFirstAncestorWhichIsA("LayerCollector")
	local ok, adornee = pcall(function()
		return holder.Adornee
	end)
	for _, part in ipairs({ ok and adornee or false, object:FindFirstAncestorWhichIsA("Attachment") or false, object:FindFirstAncestorWhichIsA("BasePart") or false }) do
		if part and part:IsA("Attachment") then
			return part.WorldPosition
		elseif part and part:IsA("BasePart") then
			return part.Position
		elseif part and part:IsA("Model") then
			return part:GetPivot().Position
		end
	end
	return nil
end

-- Podstavec, na kterém brainrot stojí.
local function standOf(podium)
	local base = podium:FindFirstChild("Base")
	local spawn = base and base:FindFirstChild("Spawn")
	return spawn and spawn:IsA("BasePart") and spawn or nil
end

--[[ Druhá záloha, funguje všude: jméno a cena jsou napsané na cedulkách nad brainroty, stačí načtená mapa. Cedulky hra
     nedává do základen, ale zvlášť do složky Debris, proto se každá přiřadí podstavci, nad kterým visí. ]]
local function fromLabels()
	local bases, plots = {}, workspace:FindFirstChild(GAME.Plots)
	local stands, places = {}, plots and plots:GetChildren() or {}
	for _, plot in ipairs(places) do
		local podiums = plot:FindFirstChild("AnimalPodiums")
		for _, podium in ipairs(podiums and podiums:GetChildren() or {}) do
			local spawn = standOf(podium)
			if spawn then
				local prompt = spawn:FindFirstChildWhichIsA("ProximityPrompt", true)
				stands[#stands + 1] = { plot = plot, slot = podium.Name, p = spawn.Position, name = prompt and string.lower(plain(prompt.ObjectText)) or "" }
			end
		end
	end
	places[#places + 1] = workspace:FindFirstChild("Debris")
	for _, place in ipairs(places) do
		for _, object in ipairs(place:GetDescendants()) do
			if object:IsA("TextLabel") then
				local owner = string.match(object.Text, "^(.+)'s Base$")
				if owner and place.Name ~= "Debris" then
					bases[place.Name] = bases[place.Name] or { [GAME.Lists[1]] = {} }
					bases[place.Name][GAME.Owner] = owner
				end
				local name = object.Name == "Price" and object.Parent:FindFirstChild("DisplayName")
				local price = name and name:IsA("TextLabel") and name.Text ~= "" and amount(object.Text)
				local position = price and placeOf(object)
				local best, near
				for _, stand in ipairs(position and stands or {}) do -- vodorovně přímo nad podstavcem, svisle v jeho patře
					local way = position - stand.p
					local far = Vector3.new(way.X, 0, way.Z).Magnitude
					if far < 5 and way.Y > -3 and way.Y < 40 and (not best or far + math.abs(way.Y) < near) then
						best, near = stand, far + math.abs(way.Y)
					end
				end
				for _, stand in ipairs(price and not best and stands or {}) do -- nevisí nad žádným: pozná se podle jména na tlačítku
					best = best or not stand.used and stand.name ~= "" and stand.name == string.lower(plain(name.Text)) and stand or nil
				end
				if best then
					local income, mutation = object.Parent:FindFirstChild("Generation"), object.Parent:FindFirstChild("Mutation")
					local key = best.plot.Name
					best.used = true
					bases[key] = bases[key] or { [GAME.Lists[1]] = {} }
					bases[key][GAME.Lists[1]][best.slot] = {
						Index = plain(name.Text), Price = price, Income = income and income:IsA("TextLabel") and amount(income.Text) or 0,
						Mutation = mutation and mutation:IsA("TextLabel") and mutation.Visible and plain(mutation.Text) or nil,
					}
				end
			end
		end
	end
	local any = false
	for name, content in pairs(bases) do
		if next(content[GAME.Lists[1]]) == nil or content[GAME.Owner] == LocalPlayer.DisplayName or content[GAME.Owner] == LocalPlayer.Name then
			bases[name] = nil
		else
			content[GAME.Owner] = content[GAME.Owner] or "?"
			any = true
		end
	end
	return any and bases or nil
end

--[[ Dotazy na základny: serveru se pošle stejná žádost, jakou při připojení posílá i hra, pro všechny základny najednou.
     Nečeká se na mapu, postavu ani obrázky. ]]
local Fetch = {}
function Fetch.new()
	return { bases = {}, tries = {}, again = {}, busy = {}, names = {}, answers = 0, waiting = 0, begin = os.clock(), changed = os.clock() }
end
function Fetch.turn(fetch) -- pošle, co ještě chybí
	local packages = ReplicatedStorage:FindFirstChild("Packages")
	local synchronizer = packages and packages:FindFirstChild("Synchronizer")
	local ask = synchronizer and synchronizer:FindFirstChild(GAME.Ask)
	fetch.channels = synchronizer and synchronizer:FindFirstChild("Channel")
	fetch.names, fetch.waiting = plotNames(fetch.channels), 0
	for _, name in ipairs(ask and ask:IsA("RemoteFunction") and fetch.names or {}) do
		if not fetch.bases[name] and (fetch.busy[name] or (fetch.tries[name] or 0) < 4) then
			fetch.waiting += 1
			if not fetch.busy[name] and os.clock() >= (fetch.again[name] or 0) then
				fetch.busy[name], fetch.tries[name] = true, (fetch.tries[name] or 0) + 1
				task.spawn(function()
					local ok, content = pcall(ask.InvokeServer, ask, name)
					if ok and type(content) == "table" then
						fetch.bases[name], fetch.changed = type(rawget(content, GAME.Cache)) == "table" and rawget(content, GAME.Cache) or content, os.clock()
						fetch.answers += 1
					end
					fetch.busy[name], fetch.again[name] = nil, os.clock() + 0.35
				end)
			end
		end
	end
end
if S.on and S.mute < 2 and game.GameId == GAME.Universe then -- hledá se: první dotazy odejdou hned, okno se zatím teprve staví
	local early = Fetch.new()
	me.fetch = early
	task.spawn(function()
		while me.alive and me.fetch == early and os.clock() - early.begin < 4 do
			pcall(Fetch.turn, early)
			task.wait()
		end
	end)
end

--[[ Přečte základny, jak nejrychleji to jde. hit = zkouška, která pozná nález: když ho má už první základna, která
     odpoví, na ostatní se nečeká. ]]
local function read(running, onlyLabels, hit)
	local fetch = not onlyLabels and me.fetch or Fetch.new()
	me.fetch = nil
	if os.clock() - fetch.begin > 4 then
		fetch = Fetch.new()
	end
	local bases, begin, looked = fetch.bases, os.clock(), 0
	local mute = S.mute >= 2 -- hra na dotaz neodpovídá, takže se na odpověď nečeká a rovnou se čtou cedulky
	local judged, foundAt, seen, seenAt = 0, nil, 0, 0
	while running() and os.clock() - begin < 14 do
		if not onlyLabels then
			Fetch.turn(fetch)
		end
		if hit and fetch.answers > judged then
			judged = fetch.answers
			foundAt = foundAt or hit(bases) and os.clock() or nil
		end
		if foundAt and (fetch.waiting == 0 or os.clock() - foundAt > 0.12) then -- jen chviličku, jestli jinde není ještě lepší
			S.mute = 0
			return bases
		end
		local spent, quiet, count, owned = os.clock() - begin, os.clock() - math.max(fetch.changed, begin), 0, 0
		for _, content in pairs(bases) do
			count += 1
			owned += ownerOf(rawget(content, GAME.Owner)) and 1 or 0
		end
		local others = math.max(1, #Players:GetPlayers() - 1)
		if count > 0 and (fetch.answers > 0 and fetch.waiting == 0 and (#fetch.names >= 8 or quiet > 0.5) or owned >= others and quiet > 0.25 or quiet > 1.5) then
			S.mute = 0
			return bases
		elseif onlyLabels or mute or spent > 1.2 and count == 0 or looked > 0 then
			if os.clock() - looked > 0.5 then
				looked = os.clock()
				if not onlyLabels and spent > 2.5 then
					fromMemory(fetch.channels, bases)
				end
				if next(bases) ~= nil then
					fetch.changed = os.clock()
				else
					local labels, total = fromLabels(), 0
					for _, content in pairs(labels or {}) do
						total += 1
						for _ in pairs(content[GAME.Lists[1]]) do
							total += 100
						end
					end
					if labels and hit and hit(labels) then
						S.mute += onlyLabels and 0 or 1
						return labels -- co hledám, už na cedulkách je
					elseif not (onlyLabels or mute or spent > 3.5) then
						seen = 0 -- odpověď ještě může přijít
					elseif total ~= seen then
						seen, seenAt = total, os.clock()
					elseif labels and os.clock() - seenAt > 1.4 and game:IsLoaded() then -- nic dalšího nepřibývá, takže mapa už je načtená
						if not onlyLabels then
							S.mute += 1
						end
						return labels
					end
				end
			end
		end
		task.wait()
	end
	return next(bases) ~= nil and bases or fromLabels()
end

-- Kolik brainrot stojí a vydělává i s mutací a vlastnostmi. nil = rozdělaný stroj, nebo ho ceník nezná (pak vrací jeho název).
local function valueOf(record)
	if type(record) ~= "table" or record.Index == nil then
		return nil
	end
	local entry = record.Income and { record.Price, record.Income, record.Index } or prices and prices.animals[tostring(record.Index)]
	if not entry then
		return nil, tostring(record.Index)
	elseif type(record.Machine) == "table" and record.Machine.Active then
		return nil
	end
	local factor, sleepy, mutation = 1, 1, record.Mutation
	if type(mutation) ~= "string" or mutation == "" or mutation == "None" then
		mutation = nil
	end
	factor += not record.Income and mutation and prices.mutations[mutation] or 0
	for key, value in pairs(type(record.Traits) == "table" and record.Traits or {}) do
		local trait = type(value) == "string" and value or tostring(key)
		if trait == GAME.SleepyTrait then
			sleepy = 0.5
		else
			factor += prices and prices.traits[trait] or 0
		end
	end
	local income = entry[2] * factor * sleepy
	return { index = tostring(record.Index), name = entry[3], price = entry[1], income = income, mutation = mutation, worth = S.kind == "price" and entry[1] or income }
end

-- Vybere z přečtených základen brainroty, které splní zadání. Vrací je od nejlepšího a k tomu nejlepší hodnotu na serveru.
local function pick(bases)
	local finds, unknown, best = {}, nil, 0
	local shown = type(S.shown) == "table" and S.shown.job == game.JobId and S.shown.keys or {}
	for name, content in pairs(bases) do
		local owner = ownerOf(rawget(content, GAME.Owner))
		if owner and owner ~= LocalPlayer.Name then
			for slot, record in next, listOf(content) do
				local found, stranger = valueOf(record)
				unknown = unknown or stranger
				if found then
					best = math.max(best, found.worth)
					found.key, found.plot, found.slot, found.owner = name .. "/" .. tostring(slot) .. "/" .. found.index, name, tostring(slot), owner
					found.content = content
					if found.worth >= S.min[S.kind] and not shown[found.key] then
						finds[#finds + 1] = found
					end
				end
			end
		end
	end
	table.sort(finds, function(a, b)
		return a.worth > b.worth
	end)
	return finds, unknown, best
end

-- Připraví ceník: uložený, a když hru mezitím předělali, načte ho znovu.
local function ready(bases)
	if not prices then
		prices = load(PRICE_FILE)
		if prices and not (type(prices.animals) == "table" and next(prices.animals) ~= nil and type(prices.mutations) == "table" and type(prices.traits) == "table") then
			prices = nil
		end
	end
	if not prices or prices.version ~= game.PlaceVersion then
		local sample
		for _, content in pairs(bases) do
			for _, record in next, listOf(content) do
				sample = sample or type(record) == "table" and record.Index or nil
			end
		end
		loadPrices(sample)
	end
	return prices ~= nil
end

---------------------------------------------------------------- vzhled: stavebnice
local C = {
	pine = Color3.fromRGB(36, 84, 66), -- kapsle
	cocoa = Color3.fromRGB(122, 82, 26), -- kapsle s nálezem
	well = Color3.fromRGB(6, 22, 17), -- prohlubně
	leaf = Color3.fromRGB(128, 236, 84),
	lime = Color3.fromRGB(222, 255, 134),
	stem = Color3.fromRGB(40, 132, 56), -- spodní hrana tlačítka
	bark = Color3.fromRGB(9, 48, 24), -- nápis na tlačítku
	cream = Color3.fromRGB(246, 253, 240),
	moss = Color3.fromRGB(166, 203, 182), -- vedlejší texty
	gold = Color3.fromRGB(255, 214, 92),
	honey = Color3.fromRGB(255, 168, 52),
	coral = Color3.fromRGB(255, 112, 96),
	brick = Color3.fromRGB(170, 44, 48),
	sky = Color3.fromRGB(112, 214, 255),
	rose = Color3.fromRGB(255, 120, 178),
	night = Color3.fromRGB(8, 20, 16),
	white = Color3.new(1, 1, 1),
	black = Color3.new(0, 0, 0),
}
local ROUND, BLACK, BOLD, MEDIUM = Enum.Font.FredokaOne, Enum.Font.GothamBlack, Enum.Font.GothamBold, Enum.Font.GothamMedium
local LEFT, CENTER = Enum.TextXAlignment.Left, Enum.TextXAlignment.Center
local HALF = Vector2.new(0.5, 0.5)

local function make(class, parent, properties)
	local object = Instance.new(class)
	for key, value in pairs(properties) do
		object[key] = value
	end
	object.Parent = parent
	return object
end
local function box(parent, x, y, w, h, color, radius, more)
	local properties = more or {}
	properties.Position = properties.Position or UDim2.fromOffset(x, y)
	properties.Size = properties.Size or UDim2.fromOffset(w, h)
	properties.BorderSizePixel = 0
	if color then
		properties.BackgroundColor3 = color
	else
		properties.BackgroundTransparency = 1
	end
	local object = make("Frame", parent, properties)
	if radius then
		make("UICorner", object, { CornerRadius = UDim.new(0, radius) })
	end
	return object
end
local function touch(parent, x, y, w, h, more) -- neviditelná plocha, na kterou se klepe
	local properties = more or {}
	properties.Text, properties.AutoButtonColor = "", false
	properties.BackgroundTransparency, properties.BorderSizePixel = 1, 0
	properties.Position, properties.Size = properties.Position or UDim2.fromOffset(x, y), properties.Size or UDim2.fromOffset(w, h)
	return make("TextButton", parent, properties)
end
local function label(parent, text, size, font, color, x, y, w, h, align)
	return make("TextLabel", parent, {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), Font = font, Text = text, TextSize = size,
		TextColor3 = color, TextXAlignment = align or LEFT, TextTruncate = Enum.TextTruncate.AtEnd,
	})
end
local function outline(parent, color, thickness, transparency)
	return make("UIStroke", parent, { Color = color, Thickness = thickness, Transparency = transparency, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end
local function shade(parent, a, b, rotation) -- gradient barvu objektu násobí, takže se dá měnit jen barva objektu
	return make("UIGradient", parent, { Color = ColorSequence.new(a, b), Rotation = rotation or 90 })
end
local function veil(parent, points, rotation) -- průhlednost po délce: { místo, průhlednost, ... }
	local keys = {}
	for i = 1, #points, 2 do
		keys[#keys + 1] = NumberSequenceKeypoint.new(points[i], points[i + 1])
	end
	return make("UIGradient", parent, { Transparency = NumberSequence.new(keys), Rotation = rotation or 0 })
end
local function halo(parent, color, blur, transparency, y, order) -- měkký stín; starší Roblox ho neumí, pak tam prostě není
	local ok, shadow = pcall(function()
		local object = Instance.new("UIShadow")
		object.Color, object.BlurRadius, object.Transparency, object.Offset, object.ZIndex = color, UDim.new(0, blur), transparency, UDim2.fromOffset(0, y), order
		object.Parent = parent
		return object
	end)
	return ok and shadow or nil
end
local function width(text, size, font)
	local ok, bounds = pcall(TextService.GetTextSize, TextService, text, size, font, Vector2.new(2000, 200))
	return ok and bounds.X or #text * size * 0.55
end
local function gray(value)
	return Color3.fromRGB(value, value, value)
end

---------------------------------------------------------------- pružiny: všechno v okně se hýbe jako na gumičce
local springs = {}
local function spring(value, speed, damping)
	local s = { x = value, to = value, v = 0, w = speed * 2 * math.pi, d = damping }
	springs[#springs + 1] = s
	return s
end
local function advance(s, dt)
	if s.x == s.to and s.v == 0 then
		return false
	end
	local off, w, d = s.x - s.to, s.w, s.d
	local decay = math.exp(-d * w * dt)
	if d < 1 then
		local c = math.sqrt(1 - d * d)
		local i, j = math.cos(w * c * dt), math.sin(w * c * dt)
		s.x, s.v = s.to + (off * (i + d * j / c) + s.v * j / (w * c)) * decay, (s.v * (i - d * j / c) - off * j * w / c) * decay
	else
		s.x, s.v = s.to + (off * (1 + w * dt) + s.v * dt) * decay, (s.v * (1 - w * dt) - off * w * w * dt) * decay
	end
	if math.abs(s.x - s.to) < 0.002 and math.abs(s.v) < 0.02 then
		s.x, s.v = s.to, 0
	end
	return true
end
local function snap(s, value)
	s.x, s.to, s.v = value, value, 0
end

-- Skupina věcí, které se objevují a mizí spolu. Pamatuje si, jak průhledná má každá být, když je vidět celá.
local function group()
	return { items = {}, alpha = -1 }
end
local function ink(set, object, property, base)
	set.items[#set.items + 1] = { object, property, base or object[property] }
	return object
end
local function fade(set, alpha)
	alpha = math.clamp(alpha, 0, 1)
	if math.abs(alpha - set.alpha) < 0.004 and alpha ~= 0 and alpha ~= 1 or alpha == set.alpha then
		return
	end
	set.alpha = alpha
	for _, item in ipairs(set.items) do
		item[1][item[2]] = 1 - (1 - item[3]) * alpha
	end
	if set.frame then
		set.frame.Visible = alpha > 0.01
	end
end

---------------------------------------------------------------- okno
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.AutoLocalize, gui.DisplayOrder = FOLDER, false, true, false, 10001
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
pcall(function()
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
end)
mount(gui)

--[[ Jedna kapsle, pět podob. Rozměry jsou v bodech, x se počítá od středu kapsle.
       mini = jen fazole, set = nastavení, run = hledá, hit = karta s nálezem, way = vede k nálezu ]]
local VIEW = {
	mini = { w = 48, h = 48, bean = { 0, 24, 1.12 }, button = { 0, 14, 20, 20 } },
	set = { w = 188, h = 128, bean = { -71, 21, 1 }, button = { 0, 89, 166, 28 } },
	run = { w = 204, h = 48, bean = { -78, 24, 1.05 }, button = { 80, 8.5, 28, 28 } },
	hit = { w = 212, h = 152, bean = { -91, 11, 0.86 }, button = { 0, 113, 190, 28 } },
	way = { w = 212, h = 48, bean = { -82, 24, 1.05 }, button = { 0, 14, 20, 20 } },
}
local RADIUS = 24
local U = {} -- všechny díly okna
local A = { -- pružiny
	w = spring(48, 2.7, 0.64), h = spring(48, 2.7, 0.68), px = spring(0, 7, 0.72), py = spring(0, 7, 0.72), pop = spring(0, 3, 0.55),
	bx = spring(0, 2.9, 0.74), by = spring(14, 2.9, 0.76), bw = spring(20, 2.9, 0.72), bh = spring(20, 2.9, 0.72), stop = spring(0, 3.6, 1), btn = spring(0, 4.5, 1), press = spring(0, 9, 0.55),
	nx = spring(0, 2.7, 0.62), ny = spring(24, 2.7, 0.62), ns = spring(1.12, 3.2, 0.5), ex = spring(0, 6, 0.8), ey = spring(0, 6, 0.8), happy = spring(0, 5, 1),
	set = spring(0, 5, 1), run = spring(0, 5, 1), hit = spring(0, 5, 1), way = spring(0, 5, 1), tone = spring(0, 3, 1), glow = spring(0, 3, 1),
	thumb = spring(0, 5, 0.72), knob = spring(0.5, 7, 0.75), grip = spring(1, 6, 0.55), bump = spring(1, 6, 0.4), shake = spring(0, 7, 0.22), tick = spring(1, 4, 0.85), tip = spring(0, 4.5, 0.62), wait = spring(0, 1.2, 1), lock = spring(0, 4, 0.5),
}
local Set, Run, Hit, Way, Btn, Stop = group(), group(), group(), group(), group(), group()

do -- kapsle
	U.holder = box(gui, 0, 0, 48, 48, nil, nil, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0) })
	U.scale = make("UIScale", U.holder, {})
	local card = box(U.holder, 0, 0, 0, 0, C.pine, RADIUS, { Size = UDim2.fromScale(1, 1), Active = true, BackgroundTransparency = 0.03 })
	U.card = card
	shade(card, C.white, gray(74), 90)
	halo(card, C.black, 20, 0.42, 7, -3)
	U.glow = halo(card, C.leaf, 22, 1, 0, -2)
	local edge = outline(card, Color3.fromRGB(190, 255, 214), 1.2, 0.35)
	veil(edge, { 0, 0, 0.45, 0.62, 1, 0.8 }, 90)
	U.edge = edge
	-- odlesk po horní hraně
	local sheen = box(card, 0, 0, 0, 0, C.white, RADIUS - 2, { Size = UDim2.new(1, -4, 0, 44), Position = UDim2.fromOffset(2, 1.5), BackgroundTransparency = 0.84 })
	veil(sheen, { 0, 0, 0.5, 0.86, 1, 1 }, 90)
	-- světlo, které při hledání obíhá kolem kapsle
	local ring = box(card, 0, 0, 0, 0, nil, RADIUS, { Size = UDim2.fromScale(1, 1) })
	U.comet = outline(ring, C.lime, 2, 1)
	U.orbit = veil(U.comet, { 0, 1, 0.62, 1, 0.86, 0.35, 1, 0 })
	U.clip = box(card, 0, 0, 0, 0, nil, nil, { Size = UDim2.fromScale(1, 1), ClipsDescendants = true })
end

do -- nastavení: podle čeho a kolik
	local w = VIEW.set.w
	local page = box(U.clip, 0, 0, w, VIEW.set.h, nil, nil, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Visible = false })
	Set.frame = page
	local bar = ink(Set, box(page, 45, 10, 131, 22, C.well, 11, { BackgroundTransparency = 0.35 }), "BackgroundTransparency")
	U.thumb = ink(Set, box(bar, 2, 2, 50, 18, C.leaf, 9, { BackgroundTransparency = 0.72 }), "BackgroundTransparency")
	ink(Set, outline(U.thumb, C.lime, 1, 0.45), "Transparency")
	U.kinds = {}
	for i, kind in ipairs({ { "price", "stojí", 2, 50 }, { "income", "vydělává", 52, 77 } }) do
		local text = ink(Set, label(bar, kind[2], 13, BOLD, C.moss, kind[3], 0, kind[4], 21, CENTER), "TextTransparency", 0)
		U.kinds[kind[1]] = { text = text, x = kind[3], w = kind[4], button = touch(bar, kind[3], -6, kind[4], 33) }
	end

	U.amount = box(page, w / 2, 50, w, 34, nil, nil, { AnchorPoint = HALF })
	U.amountScale = make("UIScale", U.amount, {})
	U.from = ink(Set, label(U.amount, "od", 14, MEDIUM, C.moss, 0, 5, 20, 28), "TextTransparency", 0)
	U.number = ink(Set, label(U.amount, "", 34, ROUND, C.gold, 0, 0, 160, 34), "TextTransparency", 0)
	U.number.TextTruncate = Enum.TextTruncate.None
	shade(U.number, C.white, Color3.fromRGB(255, 190, 132), 90)
	U.line = box(page, w / 2, 65, 110, 1.5, C.gold, 1, { AnchorPoint = HALF, Visible = false }) -- vidět je jen při psaní
	U.input = make("TextBox", page, {
		BackgroundTransparency = 1, AnchorPoint = HALF, Position = UDim2.fromOffset(w / 2, 50), Size = UDim2.fromOffset(150, 30), Font = ROUND, Text = "", TextSize = 32, TextTransparency = 1,
		TextColor3 = C.gold, ClearTextOnFocus = true, PlaceholderText = "", PlaceholderColor3 = C.moss, TextXAlignment = CENTER,
	})

	local slider = touch(page, 8, 64, w - 16, 23)
	U.slider = slider
	local rail = ink(Set, box(slider, 11, 7, w - 38, 7, C.well, 4, { BackgroundTransparency = 0.2 }), "BackgroundTransparency")
	U.rail = rail
	U.fill = ink(Set, box(rail, 0, 0, 0, 0, C.white, 4, { Size = UDim2.fromScale(0.5, 1) }), "BackgroundTransparency")
	make("UIGradient", U.fill, { Color = ColorSequence.new(C.leaf, C.gold) })
	U.knob = ink(Set, box(rail, 0, 0, 0, 0, C.cream, 9, { AnchorPoint = HALF, Size = UDim2.fromOffset(15, 15), Position = UDim2.fromScale(0.5, 0.5) }), "BackgroundTransparency")
	ink(Set, outline(U.knob, C.gold, 2.5, 0), "Transparency")
	U.knobScale = make("UIScale", U.knob, {})
	halo(U.knob, C.black, 6, 0.6, 2, -1)
end

do -- hledá: co chci a jak to jde
	local w = VIEW.run.w
	local page = box(U.clip, 0, 0, w, VIEW.run.h, nil, nil, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Visible = false })
	Run.frame = page
	U.waves = {}
	local sonar = box(page, 24, 0, w - 24 - RADIUS, VIEW.run.h, nil, nil, { ClipsDescendants = true }) -- jen rovná část kapsle, v oblých rozích by vlny koukaly ven
	for i = 1, 3 do
		local wave = box(sonar, 0, 24, 20, 20, nil, 80, { AnchorPoint = HALF })
		U.waves[i] = { frame = wave, stroke = outline(wave, C.leaf, 9, 1) } -- široký měkký pruh, tenká čára by vypadala jako škrábanec přes text
	end
	U.wait = box(page, 26, 43.5, w - 52, 1.6, C.lime, 1, { BackgroundTransparency = 1 })
	U.want = ink(Run, label(page, "", 14, BOLD, C.cream, 48, 8, 112, 16), "TextTransparency", 0)
	local slot = box(page, 48, 24, 112, 16, nil, nil, { ClipsDescendants = true })
	U.lines = {}
	for i = 1, 2 do
		U.lines[i] = label(slot, "", 13, MEDIUM, C.moss, 0, 0, 112, 16)
	end
end

do -- našel
	local w = VIEW.hit.w
	local page = box(U.clip, 0, 0, w, VIEW.hit.h, nil, nil, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0), Visible = false })
	Hit.frame = page
	local tile = ink(Hit, box(page, 12, 12, 56, 56, C.gold, 16), "BackgroundTransparency")
	U.tile = tile
	ink(Hit, outline(tile, C.lime, 1.5, 0.25), "Transparency")
	U.rays = make("UIGradient", tile, { Color = ColorSequence.new(C.white, gray(150)), Rotation = 60 })
	pcall(function() -- paprsky kolem dokola; starší Roblox nechá obyčejný přechod
		U.rays.Type = Enum.GradientType.Conical
		local keys = {}
		for i = 0, 15 do
			keys[#keys + 1] = ColorSequenceKeypoint.new(i / 15, i % 2 == 0 and C.white or Color3.fromRGB(232, 142, 40))
		end
		keys[#keys] = ColorSequenceKeypoint.new(1, C.white)
		U.rays.Color = ColorSequence.new(keys)
	end)
	U.letter = ink(Hit, label(tile, "", 34, ROUND, C.cocoa, 0, 0, 56, 56, CENTER), "TextTransparency", 0)
	U.name = ink(Hit, label(page, "", 15, BLACK, C.cream, 77, 11, 126, 30), "TextTransparency", 0)
	U.name.TextWrapped, U.name.TextYAlignment = true, Enum.TextYAlignment.Top
	U.price = ink(Hit, label(page, "", 21, ROUND, C.gold, 76, 41, 90, 21), "TextTransparency", 0)
	U.income = ink(Hit, label(page, "", 13, BOLD, C.cream, 76, 45, 80, 16), "TextTransparency", 0)
	U.where = ink(Hit, label(page, "", 13, MEDIUM, Color3.fromRGB(255, 226, 176), 13, 73, w - 26, 16), "TextTransparency", 0)
end

--[[ Kudy k nálezu: střelka, kolik kroků, které patro a zámek základny. Je na kartě i na malé kapsli, do které se karta po
     chvíli sbalí, aby při letu nezakrývala výhled. ]]
U.routes = {}
do
	local function route(page, set, x, y, right, top)
		local function fine(parent, px, py, w, h, color, radius, turn) -- drobný tvar ve čtverci 14 × 14; body jsou celé, podíly ne
			return box(parent, 0, 0, 0, 0, color, radius, { AnchorPoint = HALF, Position = UDim2.fromScale(px / 14, py / 14), Size = UDim2.fromScale(w / 14, h / 14), Rotation = turn or 0 })
		end
		local row = { set = set, right = right, top = top }
		row.needle = box(page, x, y + 8, 14, 14, nil, nil, { AnchorPoint = HALF })
		ink(set, fine(row.needle, 7, 8, 2.2, 11, C.gold, 1), "BackgroundTransparency", 0)
		for side = -1, 1, 2 do
			ink(set, fine(row.needle, 7 + side * 2.3, 4.6, 7.2, 2.2, C.gold, 1, side * 45), "BackgroundTransparency", 0)
		end
		row.text = ink(set, label(page, "", 13, BOLD, C.cream, x + 12, y, 134, 16), "TextTransparency", 0)
		row.timer = ink(set, label(page, "", 13, BOLD, C.coral, right - 40, top, 40, 16, Enum.TextXAlignment.Right), "TextTransparency", 0)
		row.lock = box(page, right - 14, top + 1, 14, 14, nil, nil, { Visible = false })
		row.shackle = fine(row.lock, 7, 5, 6, 8, nil, 3)
		row.hasp = ink(set, outline(row.shackle, C.coral, 1.8, 0), "Transparency", 0)
		row.body = ink(set, fine(row.lock, 7, 9.6, 10.4, 7.2, C.coral, 2), "BackgroundTransparency", 0)
		U.routes[#U.routes + 1] = row
	end
	route(Hit.frame, Hit, 20, 90, VIEW.hit.w - 13, 90)
	local page = box(U.clip, 0, 0, 0, 0, nil, nil, { Size = UDim2.fromScale(1, 1), Visible = false })
	Way.frame = page
	U.goal = ink(Way, label(page, "", 14, BOLD, C.gold, 48, 7, 160, 17), "TextTransparency", 0)
	route(page, Way, 54, 25, 0, 8)
end

do -- jediné tlačítko
	local body = box(U.holder, 0, 0, 20, 20, nil, nil, { AnchorPoint = Vector2.new(0.5, 0), ZIndex = 3 })
	U.button = body
	U.lip = ink(Btn, box(body, 0, 0, 0, 0, C.stem, 14, { Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(0, 3) }), "BackgroundTransparency", 0)
	local face = ink(Btn, box(body, 0, 0, 0, 0, C.leaf, 14, { Size = UDim2.fromScale(1, 1), ClipsDescendants = true }), "BackgroundTransparency", 0)
	U.face = face
	shade(face, C.white, gray(196), 90)
	local gloss = ink(Btn, box(face, 0, 0, 0, 0, C.white, 9, { Position = UDim2.new(0, 5, 0, 2), Size = UDim2.new(1, -10, 0.42, 0), BackgroundTransparency = 0.45 }), "BackgroundTransparency")
	veil(gloss, { 0, 0, 1, 0.85 }, 90)
	U.shimmer = box(face, 0, 0, 0, 0, C.white, 14, { Size = UDim2.fromScale(1, 1), Visible = false })
	U.shimmer.BackgroundTransparency = 0
	U.sweep = veil(U.shimmer, { 0, 1, 0.4, 1, 0.5, 0.35, 0.6, 1, 1, 1 }, 18)
	-- lupa a nápis
	local caption = box(face, 0, 0, 0, 0, nil, nil, { AnchorPoint = HALF, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(150, 28) })
	U.caption = caption
	Stop.off = group()
	local text = "FIND BRAINROT"
	local size = width(text, 19, ROUND)
	local left = (150 - size - 20) / 2 + 1.2
	U.lens = box(caption, left + 7, 14.2, 16, 16, nil, nil, { AnchorPoint = HALF })
	ink(Stop.off, outline(box(U.lens, 1, 1, 9, 9, nil, 5), C.bark, 2.2, 0), "Transparency", 0)
	ink(Stop.off, box(U.lens, 12.4, 12.4, 7, 2.9, C.bark, 1.4, { AnchorPoint = HALF, Rotation = 45 }), "BackgroundTransparency", 0)
	ink(Stop.off, label(caption, text, 19, ROUND, C.bark, left + 20, 0, 130, 27), "TextTransparency", 0)
	U.square = ink(Stop, box(face, 0, 0, 10, 10, C.cream, 3, { AnchorPoint = HALF, Position = UDim2.fromScale(0.5, 0.5) }), "BackgroundTransparency", 0)
	U.press = touch(body, 0, 0, 0, 0, { Position = UDim2.fromOffset(-5, -5), Size = UDim2.new(1, 10, 1, 14), ZIndex = 5 })
end

do -- fazole Senzu: má oči a kouká po serverech
	local bean = box(U.holder, 0, 0, 40, 40, nil, nil, { AnchorPoint = HALF, ZIndex = 4 })
	U.bean = bean
	U.beanScale = make("UIScale", bean, {})
	U.beanShadow = box(bean, 16, 33.6, 17, 3.4, C.night, 2, { AnchorPoint = HALF, BackgroundTransparency = 0.6 })
	local body = box(bean, 20, 20, 32, 23, C.leaf, 12, { AnchorPoint = HALF, Rotation = -16 })
	U.body = body
	make("UIGradient", body, { Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, C.white), ColorSequenceKeypoint.new(0.45, gray(226)), ColorSequenceKeypoint.new(1, gray(120)) }), Rotation = 74 })
	U.beanEdge = outline(body, Color3.fromRGB(16, 66, 32), 1.6, 0.1)
	box(body, 6, 3, 12, 5, C.white, 3, { BackgroundTransparency = 0.38, Rotation = -6 })
	U.eyes = {}
	for i, side in ipairs({ -1, 1 }) do
		local eye = box(bean, 20 + side * 5.2, 18.5 - side * 1.2, 8, 9.5, C.white, 5, { AnchorPoint = HALF, ZIndex = 2 })
		local pupil = box(eye, 4, 4.75, 4.6, 5.6, C.night, 3, { AnchorPoint = HALF })
		box(pupil, 0.7, 0.8, 1.7, 1.7, C.white, 1)
		local smile = box(bean, 20 + side * 5.6, 18 - side * 1.2, 9, 7, nil, nil, { AnchorPoint = HALF, ZIndex = 2, Visible = false })
		box(smile, 2.6, 3.4, 5.4, 2.1, C.night, 1, { AnchorPoint = HALF, Rotation = -42 })
		box(smile, 6.2, 3.4, 5.4, 2.1, C.night, 1, { AnchorPoint = HALF, Rotation = 42 })
		U.eyes[i] = { eye = eye, pupil = pupil, smile = smile }
	end
end

do -- bublina s radou
	local tip = box(U.holder, 0, 0, 204, 40, C.cream, 12, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 10), Visible = false, ZIndex = 2 })
	U.tip = tip
	U.tipScale = make("UIScale", tip, {})
	halo(tip, C.black, 14, 0.6, 4, -1)
	box(tip, 0, 0, 10, 10, C.cream, 2, { AnchorPoint = HALF, Position = UDim2.new(0.5, 0, 0, 0), Rotation = 45 })
	U.tipText = label(tip, "", 13, MEDIUM, C.bark, 12, 7, 180, 26, CENTER)
	U.tipText.TextWrapped, U.tipText.TextTruncate = true, Enum.TextTruncate.None
end

---------------------------------------------------------------- zvuky
--[[ Skript si zvuky spočítá sám a uloží je vedle sebe do složky, všechny jsou v jedné tónině. Když je executor přehrát
     neumí, použijí se zvuky, které má Roblox v sobě (ověřeno v klientovi 0.751). ]]
local RATE = 32000
local function wav(seconds, voice)
	local count = math.floor(seconds * RATE)
	local data = buffer.create(44 + count * 2)
	buffer.writestring(data, 0, "RIFF")
	buffer.writeu32(data, 4, 36 + count * 2)
	buffer.writestring(data, 8, "WAVEfmt ")
	buffer.writeu32(data, 16, 16)
	buffer.writeu16(data, 20, 1)
	buffer.writeu16(data, 22, 1)
	buffer.writeu32(data, 24, RATE)
	buffer.writeu32(data, 28, RATE * 2)
	buffer.writeu16(data, 32, 2)
	buffer.writeu16(data, 34, 16)
	buffer.writestring(data, 36, "data")
	buffer.writeu32(data, 40, count * 2)
	for i = 0, count - 1 do
		local t = i / RATE
		local ends = math.min(1, t / 0.002, (seconds - t) / 0.02) -- bez lupnutí na začátku a na konci
		buffer.writei16(data, 44 + i * 2, math.floor(math.clamp(voice(t) * ends, -1, 1) * 31000))
		if i % 1000 == 999 then
			task.wait() -- po kouskách, ať se hra nesekne
		end
	end
	return buffer.tostring(data)
end
local TAU = math.pi * 2
local function wood(t, f) -- dřevěný tón jako marimba
	return t < 0 and 0 or math.sin(TAU * f * t) * math.exp(-t * 24) + 0.32 * math.sin(TAU * f * 4 * t) * math.exp(-t * 60) + 0.1 * math.sin(TAU * f * 9.2 * t) * math.exp(-t * 150)
end
local function bell(t, f, length) -- zvonek; vysoké tóny jsou čistší, aby neskřípaly
	if t < 0 then
		return 0
	end
	local bright = 1.5 * math.clamp(1600 / f - 0.2, 0, 1) * math.exp(-t * 9)
	return math.min(1, t / 0.003) * (math.sin(TAU * f * t + bright * math.sin(TAU * f * 3.5 * t)) * math.exp(-t * 3.2 / length) + 0.25 * math.sin(TAU * f * 2 * t) * math.exp(-t * 6 / length))
end
local function slide(t, a, b, length) -- bublina: tón, který vyjede z a do b
	if t < 0 or t > length * 3 then
		return 0
	end
	local k = math.log(b / a) / length
	local turned = t < length and a * (math.exp(k * t) - 1) / k or a * (math.exp(k * length) - 1) / k + b * (t - length)
	return math.sin(TAU * turned) * math.min(1, t / 0.008) * math.exp(-math.max(0, t - length * 0.7) * 22)
end
local VOICES = {
	tuk = { 0.18, function(t)
		return 0.75 * wood(t, 523.25)
	end },
	klik = { 0.12, function(t)
		return 0.7 * math.sin(TAU * (330 * t - 520 * t * t)) * math.exp(-t * 38) + 0.22 * (math.random() * 2 - 1) * math.exp(-t * 420)
	end },
	start = { 0.62, function(t)
		return 0.55 * slide(t, 261.63, 783.99, 0.16) + 0.45 * slide(t - 0.12, 392, 1046.5, 0.16) + 0.3 * bell(t - 0.26, 1046.5, 0.45)
	end },
	konec = { 0.36, function(t)
		return 0.6 * slide(t, 783.99, 261.63, 0.17) + 0.3 * wood(t - 0.16, 261.63)
	end },
	skok = { 0.26, function(t)
		return 0.6 * slide(t, 392, 880, 0.12)
	end },
	nalez = { 2.6, function(t)
		local sum = 0
		for i, f in ipairs({ 523.25, 659.25, 783.99, 1046.5 }) do
			sum += 0.42 * bell(t - (i - 1) * 0.1, f, 0.5)
		end
		for i, f in ipairs({ 523.25, 783.99, 1046.5, 1318.51, 1567.98 }) do
			sum += 0.27 * bell(t - 0.46 - i * 0.012, f, 1.5)
		end
		for i, f in ipairs({ 2093, 2637, 3136, 2637, 4186, 3136 }) do
			sum += 0.07 * bell(t - 0.6 - i * 0.13, f, 0.5)
		end
		return sum * 0.72
	end },
	cink = { 1.1, function(t)
		return 0.42 * bell(t, 783.99, 0.6) + 0.42 * bell(t - 0.13, 1046.5, 0.8)
	end },
	ouha = { 0.46, function(t)
		return 0.62 * wood(t, 329.63) + 0.62 * wood(t - 0.14, 246.94) + 0.25 * wood(t - 0.14, 233.08)
	end },
	dopad = { 0.9, function(t) -- jméno dopadne na obrazovku: hluboký úder a cinknutí
		local drum = math.sin(TAU * (62 * t + 9 * (1 - math.exp(-t * 14)))) * math.exp(-t * 6)
		return 0.42 * drum + 0.4 * wood(t, 196) + 0.22 * wood(t, 130.81) + 0.16 * (math.random() * 2 - 1) * math.exp(-t * 60) + 0.2 * bell(t, 1046.5, 0.7)
	end },
}
local SPARE = { -- zvuk z Robloxu, rychlost
	tuk = { "volume_slider.ogg", 1.5 }, klik = { "volume_slider.ogg", 1 }, start = { "action_jump.mp3", 1.2 }, konec = { "action_jump_land.mp3", 1.2 },
	skok = { "action_jump.mp3", 1.6 }, nalez = { "volume_slider.ogg", 2 }, cink = { "volume_slider.ogg", 2.2 }, ouha = { "action_get_up.mp3", 0.9 },
	dopad = { "action_jump_land.mp3", 0.7 },
}
local Audio = { sounds = {}, next = {}, own = hasFiles and not me.plain and type(getcustomasset) == "function" }
local function voiceFile(name)
	return FOLDER .. "/zvuk_" .. name .. "_1.0.wav"
end
-- Připraví zvuk, až když je potřeba: při hledání se tak na každém serveru nenačítá nic zbytečného.
function Audio.get(name)
	if Audio.sounds[name] then
		return Audio.sounds[name]
	end
	local own, id = pcall(function()
		return Audio.own and isfile(voiceFile(name)) and getcustomasset(voiceFile(name)) or nil
	end)
	own = own and type(id) == "string"
	local voices = {}
	for i = 1, name == "tuk" and 4 or 1 do -- tuknutí při posouvání jdou rychle po sobě
		local sound = make("Sound", gui, { Name = name, SoundId = own and id or "rbxasset://sounds/" .. SPARE[name][1] })
		if own and (name == "nalez" or name == "cink" or name == "start") then
			pcall(make, "ReverbSoundEffect", sound, { DecayTime = 1.6, WetLevel = -8, DryLevel = 0 })
		end
		voices[i] = { sound = sound, base = own and 1 or SPARE[name][2], own = own }
	end
	Audio.sounds[name] = voices
	if own then
		task.delay(4, function() -- soubor se nepodařilo přehrát: vezme se zvuk z Robloxu
			for _, voice in ipairs(voices) do
				if me.alive and not voice.sound.IsLoaded and voice.sound.TimeLength == 0 then
					voice.sound.SoundId, voice.base, voice.own = "rbxasset://sounds/" .. SPARE[name][1], SPARE[name][2], false
				end
			end
		end)
	end
	return voices
end
-- Zvuky se spočítají jednou, hned po prvním spuštění, a pak už se jen berou ze složky.
function Audio.load()
	local names = { "tuk", "klik", "start", "konec", "nalez", "cink", "skok", "ouha", "dopad" }
	for _, name in ipairs(names) do
		if Audio.own and select(2, pcall(isfile, voiceFile(name))) ~= true then
			local ok = pcall(function()
				writefile(voiceFile(name), wav(VOICES[name][1], VOICES[name][2]))
			end)
			if not me.alive then
				return
			end
			for _, voice in ipairs(ok and Audio.sounds[name] or {}) do -- dosud hrál náhradní
				task.delay(3, voice.sound.Destroy, voice.sound)
				Audio.sounds[name] = nil
			end
		end
	end
	if not S.on then
		local list = {}
		for _, name in ipairs(names) do
			for _, voice in ipairs(Audio.get(name)) do
				list[#list + 1] = voice.sound
			end
		end
		pcall(function()
			game:GetService("ContentProvider"):PreloadAsync(list)
		end)
	end
end
function Audio.play(name, volume, pitch)
	pcall(function()
		local voices = Audio.get(name)
		Audio.next[name] = (Audio.next[name] or 0) % #voices + 1
		local voice = voices[Audio.next[name]]
		voice.sound.Volume, voice.sound.PlaybackSpeed = volume or 0.6, voice.base * (pitch or 1)
		voice.sound:Play()
	end)
end
local SCALE = { 0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24 } -- pentatonika: ať se posouvá jakkoli, ladí to

local buzzer
local function buzz(kind) -- krátké zavibrování, kde to telefon umí
	if me.plain then
		return
	end
	pcall(function()
		buzzer = buzzer or make("HapticEffect", workspace.CurrentCamera or workspace, {})
		buzzer.Type = Enum.HapticEffectType[kind]
		buzzer:Play()
	end)
end

---------------------------------------------------------------- co okno ukazuje
local view, held, typing = nil, nil, false
local touched = os.clock() -- kdy hráč naposledy na okno sáhl
local leap, landing = nil, nil -- skok fazole
local function jump(height, seconds, turns)
	leap = { at = os.clock(), height = height, time = seconds, turns = turns or 0 }
end

local function limitText()
	return "$" .. money(S.min[S.kind]) .. (S.kind == "income" and "/s" or "")
end
local function partOf(value)
	local range = STEPS[S.kind]
	return math.clamp((math.log(value) - math.log(range[1])) / (math.log(range[2]) - math.log(range[1])), 0, 1)
end

-- Srovná nastavení s tím, co je uložené.
local function paint()
	local text = limitText()
	local size = width(text, 34, ROUND)
	local total = size + 22
	local w = VIEW.set.w
	U.number.Text = text
	U.from.Position, U.number.Position = UDim2.fromOffset((w - total) / 2 - 1, 5), UDim2.fromOffset((w - total) / 2 + 21, 0)
	A.knob.to = partOf(S.min[S.kind])
	for name, kind in pairs(U.kinds) do
		kind.text.TextColor3 = name == S.kind and C.cream or C.moss
		if name == S.kind then
			A.thumb.to = kind.x
			U.thumb.Size = UDim2.fromOffset(kind.w, 18)
		end
	end
	U.want.Text = "Hledám od " .. text
end

--[[ Druhý řádek při hledání: zprávy se střídají, nová vyjede zespodu. Zpráva může být i funkce, ta se vypisuje živě
     (odpočet do dalšího serveru), a když vrátí nil, přeskočí se. ]]
local Ticker = { list = {}, at = 0, index = 0, front = 1 }
local function said(entry)
	return type(entry) == "function" and entry() or type(entry) == "string" and entry or nil
end
function Ticker.show(entry, color)
	local text = said(entry)
	local old, new = U.lines[Ticker.front], U.lines[3 - Ticker.front]
	if not text then
		return false
	end
	Ticker.entry, Ticker.at = entry, os.clock()
	if old.Text == text and old.TextColor3 == (color or C.moss) then
		return true
	end
	Ticker.front = 3 - Ticker.front
	new.Text, new.TextColor3 = text, color or C.moss
	snap(A.tick, 0)
	A.tick.to = 1
	return true
end
function Ticker.next()
	for _ = 1, #Ticker.list do
		Ticker.index = Ticker.index % #Ticker.list + 1
		if Ticker.show(Ticker.list[Ticker.index], Ticker.color) then
			return
		end
	end
end
function Ticker.set(list, color)
	Ticker.list, Ticker.color, Ticker.index = list, color, 0
	Ticker.next()
end

local tipUntil = 0
local function tip(text, seconds)
	local lines, row = 1, ""
	for word in string.gmatch(text, "%S+") do
		local longer = row == "" and word or row .. " " .. word
		if width(longer, 13, MEDIUM) > 178 then
			lines, row = lines + 1, word
		else
			row = longer
		end
	end
	U.tip.Size, U.tipText.Size, U.tipText.Text = UDim2.fromOffset(204, 14 + lines * 13), UDim2.fromOffset(180, lines * 13), text
	U.tip.Visible = true
	tipUntil = os.clock() + seconds
	A.tip.to = 1
end

local function open(name, instant)
	if view == name then
		return
	end
	view = name
	local v = VIEW[name]
	for key, value in pairs({
		w = v.w, h = v.h, bx = v.button[1], by = v.button[2], bw = v.button[3], bh = v.button[4], nx = v.bean[1], ny = v.bean[2], ns = v.bean[3],
		stop = name == "run" and 1 or 0, btn = (name == "mini" or name == "way") and 0 or 1, set = name == "set" and 1 or 0, run = name == "run" and 1 or 0, hit = name == "hit" and 1 or 0, way = name == "way" and 1 or 0,
		tone = (name == "hit" or name == "way") and 1 or 0, glow = name == "run" and 0.5 or name == "hit" and 1 or name == "way" and 0.6 or 0, happy = (name == "hit" or name == "way") and 1 or 0,
	}) do
		A[key].to = value
		if instant then
			snap(A[key], value)
		end
	end
	touched = os.clock()
end

---------------------------------------------------------------- 3D náhled brainrotu
local function modelOf(index, name)
	local controllers = ReplicatedStorage:FindFirstChild("Controllers")
	local stream = controllers and controllers:FindFirstChild("AssetStreamController")
	local models = ReplicatedStorage:FindFirstChild("Models")
	for _, folder in ipairs({ stream and stream:FindFirstChild("AssetCache") or false, models and models:FindFirstChild("Animals") or false }) do
		local found = folder and (folder:FindFirstChild(index) or folder:FindFirstChild(name))
		if found and not found:IsA("Model") then
			found = found:FindFirstChildWhichIsA("Model")
		end
		if found and found:FindFirstChildWhichIsA("BasePart", true) and #found:GetDescendants() < 400 then
			return found
		end
	end
	return nil
end
-- Okno s otáčejícím se modelem. nil = hra ho ještě nenačetla.
local function showcase(parent, target)
	local window, turn
	pcall(function()
		local source = not me.plain and modelOf(target.index, target.name)
		local model = source and source:Clone()
		if not model then
			return
		end
		for _, object in ipairs(model:GetDescendants()) do
			if object:IsA("LuaSourceContainer") or object:IsA("Sound") or object:IsA("BillboardGui") then
				object:Destroy()
			end
		end
		window = make("ViewportFrame", parent, {
			BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Ambient = Color3.fromRGB(205, 200, 190), LightColor = C.white, LightDirection = Vector3.new(-1, -1, -0.6),
		})
		model.Parent = window
		local middle, size = model:GetBoundingBox()
		local camera = Instance.new("Camera")
		camera.FieldOfView = 40
		camera.Parent = window
		window.CurrentCamera = camera
		turn = { camera = camera, center = middle.Position, far = math.max(size.X, size.Y, size.Z) * 1.45, up = size.Y * 0.12 }
	end)
	if window and not turn then
		window:Destroy()
	end
	return turn and window or nil, turn
end
local function spin(turn, angle)
	local eye = turn.center + Vector3.new(math.sin(angle) * turn.far, turn.up + turn.far * 0.25, math.cos(angle) * turn.far)
	turn.camera.CFrame = CFrame.lookAt(eye, turn.center)
end
local function preview(target)
	if U.model then
		U.model:Destroy()
		U.model, U.turn = nil, nil
	end
	U.letter.Visible = true
	me.previewed = target
	task.spawn(function() -- hned po připojení hra modely teprve posílá, tak se to zkouší dál
		for _ = 1, 60 do
			if not me.alive or me.previewed ~= target then
				return
			end
			U.model, U.turn = showcase(U.tile, target)
			if U.model then
				U.letter.Visible = false
				return
			end
			task.wait(0.5)
		end
	end)
end

---------------------------------------------------------------- značka nad nalezeným brainrotem přímo ve hře
local Mark = {}
function Mark.clear()
	if Mark.board then
		Mark.board:Destroy()
		Mark.board = nil
	end
	Mark.target = nil
end
function Mark.put(target)
	Mark.clear()
	Mark.target = target
	task.spawn(function()
		local until_ = os.clock() + 40
		while me.alive and Mark.target == target and os.clock() < until_ do -- mapa se může ještě načítat
			local plots = workspace:FindFirstChild(GAME.Plots)
			local plot = plots and plots:FindFirstChild(target.plot)
			local podiums = plot and plot:FindFirstChild("AnimalPodiums")
			local podium = podiums and podiums:FindFirstChild(target.slot)
			local stand = podium and standOf(podium)
			local shown = stand and pcall(function()
				local board = make("BillboardGui", gui.Parent, {
					Name = FOLDER .. "Znacka", Adornee = stand, AlwaysOnTop = true, LightInfluence = 0, Size = UDim2.fromOffset(230, 70), StudsOffsetWorldSpace = Vector3.new(0, 9, 0), ResetOnSpawn = false, MaxDistance = math.huge,
				})
				local worth = "$" .. money(target.price) .. "   $" .. money(target.income) .. "/s"
				local size = math.clamp(math.max(width(target.name, 14, BOLD), width(worth, 15, ROUND)) + 28, 90, 226)
				local arrow = box(board, 0, 0, 13, 13, C.gold, 3, { AnchorPoint = HALF, Rotation = 45 })
				outline(arrow, C.night, 2, 0)
				local flag = box(board, 0, 0, size, 38, C.gold, 13, { AnchorPoint = Vector2.new(0.5, 0), ZIndex = 2 })
				shade(flag, C.white, Color3.fromRGB(255, 198, 140), 90)
				outline(flag, C.night, 2, 0)
				label(flag, target.name, 14, BOLD, C.night, 10, 4, size - 20, 15, CENTER)
				label(flag, worth, 15, ROUND, Color3.fromRGB(112, 48, 0), 10, 19, size - 20, 15, CENTER)
				Mark.board, Mark.flag, Mark.arrow, Mark.stand, Mark.size = board, flag, arrow, stand, 0
				Mark.scales = { make("UIScale", flag, {}), make("UIScale", arrow, {}) }
			end)
			if shown then
				return
			end
			task.wait(0.25)
		end
	end)
end

---------------------------------------------------------------- konfety
local bits = {}
local PARTY = { C.gold, C.leaf, C.lime, C.sky, C.rose, C.honey, C.cream }
local function toss(parent, count, x, y, from, to, slow, fast, grain) -- vystřelí konfety z bodu mezi dvěma úhly
	for i = 1, count do
		local way, speed = math.rad(math.random(from, to)), math.random(slow, fast)
		local piece = box(parent, 0, 0, math.random(4, 7) * grain, math.random(5, 11) * grain, PARTY[i % #PARTY + 1], 2, { AnchorPoint = HALF, ZIndex = parent == gui and 9 or 2 }) -- ve velké animaci létají za jménem
		bits[#bits + 1] = {
			piece = piece, x = x, y = y, vx = math.cos(way) * speed, vy = math.sin(way) * speed,
			turn = math.random(0, 360), spin = math.random(-540, 540), age = 0, life = 1.5 + math.random() * 0.9,
		}
	end
end
local function burst(count) -- z kapsle
	local at, size = U.holder.AbsolutePosition - gui.AbsolutePosition, U.holder.AbsoluteSize
	for i = 1, count do
		toss(gui, 1, at.X + size.X * (0.2 + math.random() * 0.6), at.Y + size.Y * 0.6, 195, 345, 120, 430, 1)
	end
end

---------------------------------------------------------------- velká animace nálezu přes celou obrazovku
--[[ Fazole vyhodí z kapsle hvězdu, ta doletí doprostřed a dopadne: paprsky, 3D model, jméno po písmenech, cena, co se
     dopočítá, konfety. Pak se všechno stáhne zpátky do kapsle a ta se otevře jako karta. Hra pod tím běží, je ji vidět a
     dá se hrát: šipky k nálezu svítí od první chvíle. ]]
local ease = {}
function ease.out(t)
	return 1 - (1 - math.clamp(t, 0, 1)) ^ 3
end
function ease.both(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
function ease.back(t) -- přeletí cíl a vrátí se
	t = math.clamp(t, 0, 1) - 1
	return 1 + 2.7 * t ^ 3 + 1.7 * t ^ 2
end

local PACE = 1.6 -- kolikrát rychleji, než jak je animace rozepsaná: celá trvá necelé tři vteřiny
local Show = { hit = 0.56, leave = 3.9, over = 4.42 } -- dopad, odchod, konec
function Show.rain(size, k) -- konfety z obou dolních rohů a ze středu
	toss(Show.screen, 26, 0, size.Y * 0.86, 288, 338, math.floor(420 * k), math.floor(980 * k), k)
	toss(Show.screen, 26, size.X, size.Y * 0.86, 202, 252, math.floor(420 * k), math.floor(980 * k), k)
	toss(Show.screen, 14, size.X / 2, size.Y / 2 - 56 * k, 200, 340, math.floor(200 * k), math.floor(520 * k), k)
end
function Show.stop()
	local screen = Show.screen
	Show.screen, Show.target = nil, nil
	if screen then
		screen:Destroy()
	end
end
function Show.start(target)
	Show.stop()
	local screen = Instance.new("ScreenGui")
	screen.Name, screen.DisplayOrder, screen.ResetOnSpawn, screen.IgnoreGuiInset, screen.AutoLocalize = FOLDER .. "Nalez", 10000, false, true, false
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	pcall(function()
		screen.ScreenInsets = Enum.ScreenInsets.None
	end)
	if not mount(screen) then
		return false
	end
	local size = screen.AbsoluteSize.X > 50 and screen.AbsoluteSize or gui.AbsoluteSize -- hned po vložení ji Roblox ještě nemusí znát
	local k = math.clamp(math.min(size.Y / 400, size.X / 420), 0.7, 1.7)
	Show.screen, Show.target, Show.at, Show.k, Show.phase, Show.count, Show.turn = screen, target, os.clock(), k, 0, 0, nil
	local P = {}
	Show.parts = P
	local function radial(object, points, kind) -- od středu ke kraji; starší Roblox to neumí, tam se záře vynechá
		local gradient = veil(object, points)
		return pcall(function()
			gradient.Type = Enum.GradientType[kind or "Radial"]
		end)
	end

	P.dim = box(screen, 0, 0, 0, 0, C.night, nil, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
	radial(P.dim, { 0, 0.34, 0.6, 0.14, 1, 0 })
	local wide = math.ceil(math.sqrt(size.X ^ 2 + size.Y ^ 2)) + 40
	P.rays = box(screen, 0, 0, 0, 0, C.gold, nil, { AnchorPoint = HALF, Position = UDim2.fromScale(0.5, 0.44), Size = UDim2.fromOffset(wide, wide), BackgroundTransparency = 1 })
	local beams = {}
	for i = 0, 18 do -- devět měkkých paprsků
		beams[#beams + 1], beams[#beams + 2] = i / 18, i % 2 == 0 and 1 or 0.7
	end
	P.rays.Visible = radial(P.rays, beams, "Conical")
	P.flash = box(screen, 0, 0, 0, 0, C.cream, nil, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 8 })

	-- všechno, co se na konci stáhne do kapsle, sedí v jednom rámu
	local center = box(screen, 0, 0, 0, 0, nil, nil, { AnchorPoint = HALF, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4, 4), ZIndex = 3 })
	P.center, P.scale = center, make("UIScale", center, { Scale = k })
	P.glow = box(center, 2, -56, 440, 440, Color3.fromRGB(255, 226, 132), 220, { AnchorPoint = HALF, BackgroundTransparency = 1 })
	P.glow.Visible = radial(P.glow, { 0, 0, 0.3, 0.34, 0.62, 0.78, 1, 1 })
	P.rings = {}
	for i = 1, 3 do
		local ring = box(center, 2, -56, 40, 40, nil, 400, { AnchorPoint = HALF })
		P.rings[i] = { frame = ring, stroke = outline(ring, i == 2 and C.lime or C.gold, 5, 1) }
	end
	P.shade = box(center, 2, 27, 150, 26, C.black, 13, { AnchorPoint = HALF, BackgroundTransparency = 1 })
	P.shade.Visible = radial(P.shade, { 0, 0, 0.5, 0.5, 1, 1 }, "Elliptical")
	P.window = box(center, 2, -56, 178, 178, nil, nil, { AnchorPoint = HALF, ZIndex = 3 })
	P.windowScale = make("UIScale", P.window, { Scale = 0.01 })
	P.coin = box(P.window, 0, 0, 104, 104, C.gold, 30, { AnchorPoint = HALF, Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1 }) -- než dorazí model
	shade(P.coin, C.white, Color3.fromRGB(255, 176, 96), 70)
	P.coinEdge = outline(P.coin, C.cream, 3, 1)
	P.initial = label(P.coin, string.match(target.name, utf8.charpattern) or "?", 72, ROUND, C.cocoa, 0, 0, 104, 104, CENTER)
	P.initial.TextTransparency = 1

	-- jméno po písmenech
	local room = size.X * 0.94 / k
	local font = math.floor(math.clamp(44 * room / math.max(width(target.name, 44, ROUND) + 10, 1), 20, 44))
	local total, before = width(target.name, font, ROUND), ""
	P.letters = {}
	local split = pcall(function()
		for _, code in utf8.codes(target.name) do
			local char = utf8.char(code)
			local from = before == "" and 0 or width(before, font, ROUND)
			before ..= char
			local w = width(before, font, ROUND) - from
			if char ~= " " then
				local letter = label(center, char, font, ROUND, C.gold, 0, 0, w + 16, font + 14, CENTER)
				letter.AnchorPoint, letter.TextTransparency, letter.TextTruncate, letter.ZIndex = HALF, 1, Enum.TextTruncate.None, 5
				shade(letter, C.white, Color3.fromRGB(255, 176, 96), 90)
				local edge = make("UIStroke", letter, { Color = C.night, Thickness = 3.2, Transparency = 1 })
				P.letters[#P.letters + 1] = { label = letter, edge = edge, x = 2 - total / 2 + from + w / 2, lean = math.random(-34, 34) }
			end
		end
	end)
	if not split or #P.letters == 0 then -- jméno, které nejde rozdělit na písmena, spadne vcelku
		for _, item in ipairs(P.letters) do
			item.label:Destroy()
		end
		local whole = label(center, target.name, font, ROUND, C.gold, 0, 0, total + 20, font + 14, CENTER)
		whole.AnchorPoint, whole.TextTransparency, whole.TextTruncate, whole.ZIndex = HALF, 1, Enum.TextTruncate.None, 5
		P.letters = { { label = whole, edge = make("UIStroke", whole, { Color = C.night, Thickness = 3.2, Transparency = 1 }), x = 2, lean = 0 } }
	end

	-- cena, výdělek a štítky
	local price, income = "$" .. money(target.price), "$" .. money(target.income) .. "/s"
	local a, b = width(price, 32, ROUND), width(income, 20, ROUND)
	local left = 2 - (a + b + 14) / 2
	P.lines = { { x = left, y = 84, text = label(center, "", 32, ROUND, C.cream, left, 84, a + 12, 34) }, { x = left + a + 14, y = 92, text = label(center, income, 20, ROUND, C.lime, left + a + 14, 92, b + 12, 24) } }
	for _, line in ipairs(P.lines) do
		line.text.TextTransparency, line.text.TextTruncate, line.text.ZIndex = 1, Enum.TextTruncate.None, 5
		line.edge = make("UIStroke", line.text, { Color = C.night, Thickness = 2.4, Transparency = 1 })
	end
	P.chips = {}
	local names, whole = {}, -8
	if target.mutation then
		names[1] = { target.mutation, C.lime, C.bark }
	end
	if target.owner ~= "?" then
		names[#names + 1] = { "má ho " .. target.owner, C.night, C.cream }
	end
	for _, item in ipairs(names) do
		item[4] = width(item[1], 14, BOLD) + 24
		whole += item[4] + 8
	end
	local x = 2 - whole / 2
	for i, item in ipairs(names) do
		local chip = box(center, x + item[4] / 2, 136, item[4], 25, item[2], 12.5, { AnchorPoint = HALF, BackgroundTransparency = 1, ZIndex = 5 })
		local text = label(chip, item[1], 14, BOLD, item[3], 0, 0, item[4], 24, CENTER)
		text.TextTransparency = 1
		P.chips[i] = { chip = chip, text = text, scale = make("UIScale", chip, { Scale = 0.01 }), solid = item[2] == C.night and 0.25 or 0 }
		x += item[4] + 8
	end

	-- hvězda, která sem doletí, její ocas a jiskry kolem jména
	P.star = box(screen, 0, 0, 20 * k, 20 * k, C.cream, 10 * k, { AnchorPoint = HALF, ZIndex = 7 })
	halo(P.star, C.gold, 26, 0.05, 0, -1)
	P.tail = {}
	for i = 1, 10 do
		local r = (17 - i * 1.4) * k
		P.tail[i] = box(screen, 0, 0, r, r, C.gold:Lerp(C.leaf, i / 14), r / 2, { AnchorPoint = HALF, ZIndex = 6, BackgroundTransparency = 1 })
	end
	P.sparks = {}
	for i = 1, 12 do
		local spark = box(center, 0, 0, 16, 16, nil, nil, { AnchorPoint = HALF, ZIndex = 6 })
		local arms = {}
		for j = 0, 1 do
			arms[j + 1] = box(spark, 8, 8, 16, 2.6, C.cream, 1.3, { AnchorPoint = HALF, Rotation = j * 90, BackgroundTransparency = 1 })
		end
		P.sparks[i] = { frame = spark, arms = arms, at = 0.35 + i * 0.13, x = 0, y = 0 }
	end
	return true
end

-- Jeden snímek animace. home = střed kapsle na obrazovce.
function Show.step(now, home)
	local P, k, t = Show.parts, Show.k, (now - Show.at) * PACE
	local size = Show.screen.AbsoluteSize
	local away = ease.both((t - Show.leave) / (Show.over - Show.leave))
	local u = t - Show.hit -- čas od dopadu
	local seen = math.clamp(t / 0.3, 0, 1) * (1 - away)
	P.dim.BackgroundTransparency = 1 - 0.62 * seen

	-- let hvězdy obloukem doprostřed
	local goal = Vector2.new(size.X / 2, size.Y / 2 - 56 * k)
	local bend = Vector2.new(home.X + (goal.X - home.X) * 0.2 + size.X * 0.22, math.min(home.Y, goal.Y) + (goal.Y - home.Y) * 0.35)
	local function path(q)
		q = ease.both(math.clamp(q, 0, 1))
		local e = 1 - q
		return home * (e * e) + bend * (2 * e * q) + goal * (q * q)
	end
	local fly = (t - 0.12) / (Show.hit - 0.12)
	local at = path(fly)
	P.star.Visible = fly > 0 and fly < 1
	P.star.Position = UDim2.fromOffset(at.X, at.Y)
	for i, dot in ipairs(P.tail) do
		local q = fly - i * 0.045
		local place = path(q)
		dot.Position = UDim2.fromOffset(place.X, place.Y)
		dot.BackgroundTransparency = q > 0 and q < 1 and 0.15 + i * 0.075 or 1
	end

	if u >= 0 and Show.phase == 0 then -- dopad
		Show.phase = 1
		Audio.play("dopad", 0.9)
		buzz("GameplayExplosion")
		Show.rain(size, k)
	end
	local grown = ease.back(u / 0.5)
	P.flash.BackgroundTransparency = u >= 0 and math.clamp(0.68 + u / 0.26 * 0.32, 0, 1) or 1
	P.rays.BackgroundTransparency = u >= 0 and 1 - math.clamp(u / 0.4, 0, 1) * (1 - away) or 1
	P.rays.Rotation = u * 9
	P.glow.BackgroundTransparency = u >= 0 and 1 - math.clamp(u / 0.2, 0, 1) * (0.78 + 0.14 * math.sin(now * 5)) * (1 - away) or 1
	for i, ring in ipairs(P.rings) do
		local q = (u - (i - 1) * 0.1) / 0.75
		local r = 40 + 560 * ease.out(q)
		ring.frame.Size = UDim2.fromOffset(r, r)
		ring.stroke.Transparency, ring.stroke.Thickness = q > 0 and q < 1 and 0.1 + 0.9 * q or 1, 6 - 5 * math.clamp(q, 0, 1)
	end

	-- model, nebo mince s písmenem, dokud ho hra neposlala
	P.windowScale.Scale = u > 0 and math.max(grown, 0.01) or 0.01
	P.window.Position = UDim2.fromOffset(2, -56 + math.sin(now * 2.2) * 4)
	P.shade.BackgroundTransparency = u > 0 and 1 - 0.6 * math.clamp(grown, 0, 1) * (1 - away) or 1
	if not Show.turn and u > -0.4 and now > (Show.look or 0) then
		Show.look = now + 0.3
		Show.window, Show.turn = showcase(P.window, Show.target)
	end
	local coin = Show.turn == nil and u > 0 and 1 - away or 0
	P.coin.BackgroundTransparency, P.coinEdge.Transparency, P.initial.TextTransparency = 1 - coin, 1 - coin, 1 - coin
	P.coin.Rotation = math.sin(now * 2.4) * 7
	if Show.turn then
		spin(Show.turn, 0.5 + math.max(u, 0) * 1.5 - 5 * (1 - ease.out(u / 0.8)))
		Show.window.ImageTransparency = away
	end

	-- písmena padají jedno po druhém, pak přes ně přejde vlna
	for i, item in ipairs(P.letters) do
		local q = (u - 0.1 - (i - 1) * 0.036) / 0.42
		local wave = math.clamp((u - 1.35 - i * 0.035) / 0.34, 0, 1)
		local hop = math.sin(wave * math.pi)
		item.label.Position = UDim2.fromOffset(item.x, 58 - 74 * (1 - ease.back(q)) - hop * 9)
		item.label.Rotation = item.lean * (1 - ease.back(q)) + hop * (i % 2 == 0 and 5 or -5)
		item.label.TextColor3 = C.gold:Lerp(C.white, hop)
		local alpha = math.clamp(q * 3, 0, 1) * (1 - away)
		item.label.TextTransparency, item.edge.Transparency = 1 - alpha, 1 - alpha
	end

	-- cena se dopočítá nahoru
	local q = (u - 0.62) / 0.75
	if q > 0 then
		P.lines[1].text.Text = "$" .. money(q >= 1 and Show.target.price or Show.target.price * ease.out(q))
		local tick = math.min(math.floor(q * 9), 9)
		if tick > Show.count and Show.count < 9 then
			Show.count = tick
			Audio.play("tuk", 0.35, 2 ^ (SCALE[math.min(tick + 1, #SCALE)] / 12))
		end
	end
	for i, line in ipairs(P.lines) do
		local r = (u - 0.55 - i * 0.12) / 0.4
		local alpha = math.clamp(r * 2.5, 0, 1) * (1 - away)
		line.text.TextTransparency, line.edge.Transparency = 1 - alpha, 1 - alpha
		line.text.Position = UDim2.fromOffset(line.x, line.y + 18 * (1 - ease.back(r)))
	end
	for i, item in ipairs(P.chips) do
		local r = (u - 1.05 - i * 0.12) / 0.4
		local alpha = math.clamp(r * 3, 0, 1) * (1 - away)
		item.scale.Scale = math.max(r > 0 and ease.back(r) or 0.01, 0.01)
		item.chip.BackgroundTransparency, item.text.TextTransparency = 1 - (1 - item.solid) * alpha, 1 - alpha
	end
	for _, spark in ipairs(P.sparks) do -- jiskry zasvítí, zhasnou a objeví se jinde
		local r = (u - spark.at) / 0.55
		if r > 1 then
			spark.at, spark.x, spark.y = u + math.random() * 0.5, math.random(-215, 215), math.random(-140, 84)
			r = 0
		end
		local bright = r > 0 and spark.x ~= 0 and math.sin(r * math.pi) * (1 - away) or 0
		spark.frame.Position, spark.frame.Rotation = UDim2.fromOffset(spark.x, spark.y), 45 * r
		for _, arm in ipairs(spark.arms) do
			arm.BackgroundTransparency, arm.Size = 1 - bright, UDim2.fromOffset(18 * bright, 2.6)
		end
	end

	-- nakonec se všechno stáhne do kapsle
	local middle = Vector2.new(size.X / 2, size.Y / 2)
	local place = middle:Lerp(home, away)
	P.center.Position, P.scale.Scale = UDim2.fromOffset(place.X, place.Y), math.max(k * (1 - 0.93 * away), 0.02)
	if t >= Show.over then
		Show.stop()
		return true
	end
	return false
end

---------------------------------------------------------------- mapa: kde která základna stojí a kudy se do ní jde
--[[ Nic tu není napevno. Na každém serveru se znovu změří, kde základny stojí, kolik mají pater (podle výšky podstavců) a
     kde jsou dveře a otvory do vyšších pater (podle laserů), takže nezáleží na tom, kterou základnu kdo dostal.
     Souřadnice v základně: a = směrem k ulici, b = do strany, y = výška. ]]
local UP = Vector3.new(0, 1, 0)
local Map = { bases = {}, corners = {}, links = {}, ground = 0, when = -99 }

local function body()
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root, humanoid, character
	end
	return nil
end
function Map.at(base, a, b, y)
	return Vector3.new(base.pivot.X, y, base.pivot.Z) + base.out * a + base.side * b
end
function Map.locals(base, position)
	local way = position - base.pivot
	return way:Dot(base.out), way:Dot(base.side)
end
local function extent(base, part) -- kolik místa v základně díl zabírá
	local frame, size = part.CFrame, part.Size
	local function reach(axis)
		return (math.abs(frame.RightVector:Dot(axis)) * size.X + math.abs(frame.UpVector:Dot(axis)) * size.Y + math.abs(frame.LookVector:Dot(axis)) * size.Z) / 2
	end
	local a, b = Map.locals(base, frame.Position)
	local da, db, dy = reach(base.out), reach(base.side), reach(UP)
	return { a1 = a - da, a2 = a + da, b1 = b - db, b2 = b + db, y1 = frame.Position.Y - dy, y2 = frame.Position.Y + dy }
end
local function under(from, depth) -- výška podlahy pod daným místem
	local ok, hit = pcall(function()
		local rule = RaycastParams.new()
		rule.FilterType = Enum.RaycastFilterType.Exclude
		rule.FilterDescendantsInstances = { LocalPlayer.Character }
		rule.RespectCanCollide = true
		return workspace:Raycast(from, UP * -depth, rule)
	end)
	return ok and hit and hit.Position.Y or nil
end

local function measure(plot)
	local function part(name)
		local found = plot:FindFirstChild(name)
		return found and found:IsA("BasePart") and found or nil
	end
	local spots, podiums = {}, plot:FindFirstChild("AnimalPodiums")
	for _, podium in ipairs(podiums and podiums:GetChildren() or {}) do
		local stand = standOf(podium)
		spots[#spots + 1] = stand and stand.Position or nil
	end
	if #spots < 2 then
		return nil -- ještě se nenačetla
	end
	table.sort(spots, function(p, q)
		return p.Y < q.Y
	end)
	local pivot = plot:GetPivot().Position
	local base = { plot = plot, name = plot.Name, pivot = pivot, floors = {}, doors = {} }
	local mark = part("PlotSign") or part("DeliveryHitbox") -- průčelí je tam, kde visí cedule
	local front = mark and mark.Position - pivot or Vector3.new(GAME.StreetX - pivot.X, 0, 0)
	base.out = math.abs(front.X) > math.abs(front.Z) and Vector3.new(math.sign(front.X), 0, 0) or Vector3.new(0, 0, math.sign(front.Z))
	base.side = Vector3.new(base.out.Z, 0, -base.out.X)
	local room = part("StealHitbox")
	room = room and extent(base, room)
	if not room or room.a2 - room.a1 < 15 or room.b2 - room.b1 < 15 then
		room = GAME.Room
	end
	base.room = room
	local midA, midB = (room.a1 + room.a2) / 2, (room.b1 + room.b2) / 2

	for _, spot in ipairs(spots) do
		local last = base.floors[#base.floors]
		if not last or spot.Y - last.podium > 8 then
			base.floors[#base.floors + 1] = { podium = spot.Y, low = spot.Y - 2 }
		end
	end
	for _, floor in ipairs(base.floors) do
		local lows = {}
		for _, place in ipairs({ { 8, 8 }, { 8, -8 }, { -5, 9 }, { -5, -9 }, { 1, 0 } }) do
			lows[#lows + 1] = under(Map.at(base, midA + place[1], midB + place[2], floor.podium + 4), 9)
		end
		table.sort(lows) -- stolek ani díra v podlaze nejsou podlaha, bere se výška, na které se paprsky shodnou
		floor.low = math.clamp(lows[math.ceil(#lows * 0.4)] or floor.low, floor.podium - 5, floor.podium - 0.5)
	end
	base.roof = base.floors[#base.floors].low + 16 -- výš už je venku
	local top = under(Map.at(base, midA, midB, base.roof + 45), 55)
	base.top = top and top > base.roof - 6 and top or base.roof + 1 -- povrch střechy

	-- dveře: každý laser je jedny. Vodorovný leží v otvoru, kterým se jde o patro výš.
	local lasers = plot:FindFirstChild("LaserHitbox")
	for _, laser in ipairs(lasers and lasers:GetDescendants() or {}) do
		if laser:IsA("BasePart") then
			local place = extent(base, laser)
			local da, db, dy = place.a2 - place.a1, place.b2 - place.b1, place.y2 - place.y1
			local door = { part = laser, a = (place.a1 + place.a2) / 2, b = (place.b1 + place.b2) / 2, from = 0 }
			if dy < da and dy < db then
				local near = 6
				for i = 2, #base.floors do -- menší základna může mít laser i pro patro, které ještě nemá; ten nikam nevede
					local gap = math.abs(base.floors[i].low - (place.y1 + place.y2) / 2)
					if gap < near then
						door.level, door.from, door.hatch, near = i, i - 1, true, gap
					end
				end
			else
				local most = 5
				for i, floor in ipairs(base.floors) do
					local ceiling = base.floors[i + 1] and base.floors[i + 1].low or floor.low + 16
					local overlap = math.min(place.y2, ceiling) - math.max(place.y1, floor.low)
					if overlap > most then
						door.level, most = i, overlap
					end
				end
				door.frontal = da < db
				door.way = door.frontal and (door.a > midA and 1 or -1) or door.b > midB and 1 or -1
				door.half = (door.frontal and da or db) / 2
				local first, last = door.frontal and place.b1 or place.a1, door.frontal and place.b2 or place.a2
				local slack = math.min(2.5, (last - first) / 2)
				door.first, door.last = first + slack, last - slack
				if door.frontal and door.way == 1 and door.level == 1 then
					base.front = math.max(base.front or door.a, door.a)
				end
			end
			if door.level then
				base.doors[#base.doors + 1] = door
			end
		end
	end
	local open = base.front ~= nil
	base.front = base.front or room.a2 + 2.3
	if not open then -- laser u vchodu není vidět, vchod je i tak vepředu
		table.insert(base.doors, 1, { level = 1, from = 0, frontal = true, way = 1, half = 0.5, a = base.front, b = midB, first = math.min(room.b1 + 6, midB), last = math.max(room.b2 - 6, midB) })
	end
	local p, q = Map.at(base, room.a1 - 1, room.b1 - 1, 0), Map.at(base, base.front + 1, room.b2 + 1, 0)
	base.rect = { x1 = math.min(p.X, q.X), x2 = math.max(p.X, q.X), z1 = math.min(p.Z, q.Z), z2 = math.max(p.Z, q.Z) }
	return base
end

local function span(rect, grow, p, q) -- ve které části úsečky vede přímka nad obdélníkem; nil = vůbec
	local first, last = 0, 1
	for _, side in ipairs({ { p.X, q.X, rect.x1 - grow, rect.x2 + grow }, { p.Z, q.Z, rect.z1 - grow, rect.z2 + grow } }) do
		local from, way = side[1], side[2] - side[1]
		if math.abs(way) < 1e-6 then
			if from <= side[3] or from >= side[4] then
				return nil
			end
		else
			local a, b = (side[3] - from) / way, (side[4] - from) / way
			first, last = math.max(first, math.min(a, b)), math.min(last, math.max(a, b))
			if first >= last then
				return nil
			end
		end
	end
	return first, last
end
local function within(rect, grow, p)
	return p.X > rect.x1 - grow and p.X < rect.x2 + grow and p.Z > rect.z1 - grow and p.Z < rect.z2 + grow
end
local BODY = 1.5 -- jak daleko od zdi se dá projít
local function free(p, q) -- dá se mezi dvěma místy jít nebo letět rovně, aniž by v cestě stála základna?
	for _, base in ipairs(Map.bases) do
		local rect, roof = base.rect, base.top - 0.5
		if not (within(rect, 0, p) and p.Y < roof or within(rect, 0, q) and q.Y < roof) then
			local first, last = span(rect, (within(rect, BODY, p) or within(rect, BODY, q)) and 0 or BODY, p, q)
			if first and math.min(p.Y + (q.Y - p.Y) * first, p.Y + (q.Y - p.Y) * last) < roof then
				return false
			end
		end
	end
	return true
end
local function long(points, from, to) -- délka lomené cesty a místo, kde končí
	local sum = 0
	for _, p in ipairs(points) do
		sum, from = sum + (p - from).Magnitude, p
	end
	return sum + (to and (to - from).Magnitude or 0), from
end

-- Změří všechny základny. Když se rozestavení nezměnilo, cesty mezi rohy se nepočítají znovu.
function Map.scan()
	local plots, bases, stamp = workspace:FindFirstChild(GAME.Plots), {}, {}
	for _, plot in ipairs(plots and plots:GetChildren() or {}) do
		local ok, base = pcall(measure, plot)
		if ok and base then
			bases[#bases + 1], bases[plot.Name] = base, base
			stamp[#stamp + 1] = string.format("%.0f %.0f %.0f %.0f", base.rect.x1, base.rect.x2, base.rect.z1, base.rect.z2)
		elseif not ok and not Map.told then
			Map.told = true
			note("zakladnu nejde zmerit", base)
		end
	end
	Map.bases, Map.when = bases, os.clock()
	if #bases == 0 then
		return
	end
	Map.ground = math.huge
	for _, base in ipairs(bases) do
		local low = base.floors[1].low
		Map.ground = math.min(Map.ground, under(Map.at(base, base.front + 16, 0, low + 6), 40) or low)
	end
	stamp = table.concat(stamp, ",")
	if stamp ~= Map.stamp then
		Map.stamp, Map.corners, Map.links = stamp, {}, {}
		for _, base in ipairs(bases) do
			local rect, off = base.rect, BODY + 1.5
			for _, spot in ipairs({ { rect.x1 - off, rect.z1 - off }, { rect.x1 - off, rect.z2 + off }, { rect.x2 + off, rect.z1 - off }, { rect.x2 + off, rect.z2 + off } }) do
				Map.corners[#Map.corners + 1] = Vector3.new(spot[1], Map.ground, spot[2])
			end
		end
		for i, p in ipairs(Map.corners) do
			Map.links[i] = Map.links[i] or {}
			for j = i + 1, #Map.corners do
				local q = Map.corners[j]
				if free(p, q) then
					Map.links[j] = Map.links[j] or {}
					Map.links[i][j], Map.links[j][i] = (q - p).Magnitude, (q - p).Magnitude
				end
			end
		end
	end
end

-- Ve které základně a v kolikátém patře místo leží; nil = venku.
function Map.where(position)
	for _, base in ipairs(Map.bases) do
		local a, b = Map.locals(base, position)
		local room = base.room
		if a > room.a1 - 1 and a < base.front and b > room.b1 - 1 and b < room.b2 + 1 and position.Y > base.floors[1].low - 2 and position.Y < base.roof then
			local level = 1
			for i = 2, #base.floors do
				level = position.Y > base.floors[i].low - 1 and i or level
			end
			return base, level
		end
	end
	return nil
end

-- Nejkratší cesta venku: rovně, a když stojí v cestě základna, přes rohy, které ji nejmíň prodlouží. Kdo letí, může i horem.
local function around(from, to, flies)
	if free(from, to) then
		return { to }
	end
	local far, back, done, best, last = {}, {}, {}, math.huge, nil
	for i, corner in ipairs(Map.corners) do
		far[i] = free(from, corner) and (corner - from).Magnitude or math.huge
	end
	while true do
		local here
		for i in ipairs(Map.corners) do
			if not done[i] and far[i] < (here and far[here] or best) then
				here = i
			end
		end
		if not here then
			break
		end
		done[here] = true
		if free(Map.corners[here], to) and far[here] + (to - Map.corners[here]).Magnitude < best then
			best, last = far[here] + (to - Map.corners[here]).Magnitude, here
		end
		for j, length in pairs(Map.links[here]) do
			if far[here] + length < far[j] then
				far[j], back[j] = far[here] + length, here
			end
		end
	end
	local path = { to }
	while last do
		table.insert(path, 1, Map.corners[last])
		last = back[last]
	end
	if flies or from.Y > Map.ground + 10 then
		local high = from.Y
		for _, base in ipairs(Map.bases) do
			high = span(base.rect, BODY, from, to) and math.max(high, base.top + (within(base.rect, 0, from) and 0.5 or 5)) or high
		end
		local over = { Vector3.new(from.X, high, from.Z), Vector3.new(to.X, high, to.Z), to }
		if high - from.Y < 0.5 then
			table.remove(over, 1)
		end
		path = long(over, from) < best and over or path
	end
	return path
end

-- Všechny způsoby, jak se v základně dostat z patra do patra; 0 = venku.
local function ways(base, from, to)
	local found, list, seen = {}, {}, {}
	local function walk(area)
		if area == to then
			found[#found + 1] = table.clone(list)
			return
		end
		seen[area] = true
		for _, door in ipairs(base.doors) do
			local other = door.level == area and door.from or door.from == area and door.level or nil
			if other and not seen[other] and (other ~= 0 or to == 0) then
				list[#list + 1] = { door = door, up = door.from == area }
				walk(other)
				list[#list] = nil
			end
		end
		seen[area] = nil
	end
	walk(from)
	return found
end
-- Místa, kterými se dveřmi projde: před nimi a za nimi, co nejpříměji k cíli.
local function through(base, list, place)
	local points = {}
	for _, item in ipairs(list) do
		local door, outer, inner = item.door, nil, nil
		local low = base.floors[door.level].low
		if door.hatch then
			outer, inner = Map.at(base, door.a, door.b, base.floors[door.from].low), Map.at(base, door.a, door.b, low)
		else
			local a, b = Map.locals(base, place)
			local along = math.clamp(door.frontal and b or a, door.first, door.last)
			local function spot(off, y)
				return door.frontal and Map.at(base, door.a + door.way * off, along, y) or Map.at(base, along, door.b + door.way * off, y)
			end
			outer, inner = spot(door.half + 5, door.level == 1 and Map.ground or low), spot(-door.half - 3, low)
		end
		points[#points + 1], points[#points + 2] = item.up and outer or inner, item.up and inner or outer
	end
	return points
end
--[[ Celá cesta od nohou hráče až k podstavci: ven ze základny, ve které zrovna je, po ulici kolem ostatních a dveřmi dovnitř
     do správného patra. Otevřené dveře mají přednost před zavřenými, a kdo letí, může i horem. ]]
function Map.route(from, base, level, goal, flies)
	local here, floor = Map.where(from)
	local reach, entries = level, {}
	while #entries == 0 and reach > 0 do -- když do patra není vidět vchod, dovede aspoň pod něj
		entries = ways(base, here == base and floor or 0, reach)
		reach -= #entries == 0 and 1 or 0
	end
	local exits = here and here ~= base and ways(here, floor, 0) or {}
	exits[1], entries[1] = exits[1] or {}, entries[1] or {}
	local best
	for _, out in ipairs(exits) do
		local first = here and through(here, out, from) or {}
		local far, leave = long(first, from)
		for _, into in ipairs(entries) do
			local second = through(base, into, goal)
			local whole, shut = far + long(second, leave, goal), nil
			for _, item in ipairs(into) do
				local door = item.door
				whole += door.level > 1 and not door.hatch and not flies and 200 or 0
				if door.part and door.part.CanCollide then
					whole, shut = whole + 40, shut or door
				end
			end
			if not best or whole < best.whole then
				best = { whole = whole, first = first, second = second, leave = leave, shut = shut, into = into }
			end
		end
	end
	local points = { from }
	for _, p in ipairs(best.first) do
		points[#points + 1] = p
	end
	local inside = 1
	if here ~= base then
		for _, p in ipairs(around(best.leave, best.second[1] or goal, flies)) do
			points[#points + 1] = p
		end
		inside = #points
	end
	for i = here == base and 1 or 2, #best.second do
		points[#points + 1] = best.second[i]
	end
	if reach < level and reach > 0 then
		points[#points + 1] = Vector3.new(goal.X, base.floors[reach].low, goal.Z)
	end
	points[#points + 1] = goal
	local known = best.into[1] ~= nil and best.into[1].door.part ~= nil
	return { points = points, inside = inside, shut = best.shut, known = known }
end

---------------------------------------------------------------- létací gear: když ho mám, dá mi ho rovnou do ruky
local Gear = {}
local function bare(text) -- jen písmena, ať nevadí mezery ani apostrof
	return (string.gsub(string.lower(text), "%A", ""))
end
function Gear.best(character)
	local best, rank, any = nil, math.huge, false
	for _, place in ipairs({ character or false, LocalPlayer:FindFirstChildOfClass("Backpack") or false }) do
		for _, tool in ipairs(place and place:GetChildren() or {}) do
			if tool:IsA("Tool") then
				any = true
				local order = table.find(GAME.Flying, bare(tool.Name)) or tool:GetAttribute(GAME.FreeFlight) and 90 or nil
				if order and order < rank then
					best, rank = tool, order
				end
			end
		end
	end
	return best, any
end
-- Hned po připojení postava ani věci ještě nejsou, proto se to chvíli zkouší. Vrací jméno, nebo nil, když žádný nemám.
function Gear.take(going)
	local begin, seen, tries = os.clock(), nil, 0
	while going() and os.clock() - begin < 25 and tries < 6 do
		local root, humanoid, character = body()
		if root and LocalPlayer:GetAttribute("Stealing") ~= true then
			local tool, any = Gear.best(character)
			if tool and tool.Parent == character then
				return tool.Name
			elseif tool then
				tries += 1
				pcall(humanoid.EquipTool, humanoid, tool)
			elseif any then
				seen = seen or os.clock()
				if os.clock() - seen > 5 then
					return nil -- ostatní věci už dorazily, létací mezi nimi není
				end
			end
		end
		task.wait(0.1)
	end
	return nil
end

---------------------------------------------------------------- průvodce: šipky ve hře od nohou až k nálezu
--[[ Šipky i sloup světla jsou jen značky, které vidí hráč. Nejsou to díly, takže do nich nejde narazit ani na ně kliknout. ]]
local Guide = { turn = 0, arrows = {}, brackets = {}, shown = 0, near = false }
me.guide = Guide -- ať se dá zvenku zkontrolovat, kudy vede
local GAP, COUNT, ARM = 6, 26, 2.4 -- rozestup šipek, kolik jich je vidět před hráčem a jak dlouhé má šipka rameno

local function mark(size, color, order) -- svítící kvádr, je vidět i skrz zdi
	local object = make("BoxHandleAdornment", Guide.folder, { Adornee = workspace.Terrain, AlwaysOnTop = true, ZIndex = order, Color3 = color, Transparency = 1, Size = size })
	pcall(function()
		object.AdornCullingMode = Enum.AdornCullingMode.Never
	end)
	return object
end
local function arrow(order)
	return { size = 1, alpha = 0, mark(Vector3.new(ARM, 0.16, 0.7), C.leaf, order), mark(Vector3.new(ARM, 0.16, 0.7), C.leaf, order) }
end
local function hide(item)
	if item.alpha > 0 then
		item.alpha, item[1].Transparency, item[2].Transparency = 0, 1, 1
	end
end
-- Položí šipku na místo: ukazuje dopředu a leží v rovině, ke které je kolmý směr up.
local function aim(item, place, forward, up, size, color, alpha)
	if alpha < 0.02 then
		hide(item)
		return
	end
	if math.abs(size - item.size) > 0.04 * item.size then
		item.size = size
		item[1].Size, item[2].Size = Vector3.new(ARM * size, 0.16, 0.7 * size), Vector3.new(ARM * size, 0.16, 0.7 * size)
	end
	item.alpha = alpha
	size = item.size
	local right = forward:Cross(up)
	for i = 1, 2 do
		local along = (right * (i == 1 and 1 or -1) - forward).Unit -- od špičky dozadu a do strany
		local arm = item[i]
		arm.CFrame = CFrame.fromMatrix(place + forward * (0.7 * size) + along * ((ARM / 2 - 0.35) * size), along, up, along:Cross(up))
		arm.Color3, arm.Transparency = color, 1 - alpha
	end
end

local function standFor(target) -- podstavec, na kterém nález stojí
	if not (target.stand and target.stand.Parent) then
		local plots = workspace:FindFirstChild(GAME.Plots)
		local plot = plots and plots:FindFirstChild(target.plot)
		local podiums = plot and plot:FindFirstChild("AnimalPodiums")
		local podium = podiums and podiums:FindFirstChild(target.slot)
		target.stand = podium and standOf(podium) or nil
	end
	return target.stand
end
local function modelAt(plot, stand, target) -- brainrot, který na podstavci stojí
	for _, object in ipairs(plot:GetChildren()) do
		if object:IsA("Model") and (object.Name == target.index or object.Name == target.name or object:FindFirstChildOfClass("AnimationController") or object:FindFirstChildOfClass("Humanoid")) then
			local way = object:GetPivot().Position - stand.Position
			if way.X * way.X + way.Z * way.Z < 20 and way.Y > -4 and way.Y < 14 then
				return object
			end
		end
	end
	return nil
end
local function carried(target) -- nese hráč zrovna tohohle brainrota?
	return LocalPlayer:GetAttribute("Stealing") == true and (LocalPlayer:GetAttribute("StealingIndex") or target.index) == target.index
end
local function locks(content) -- kdy se která patra odemknou, jak to říká server
	local ends = {}
	for key, value in pairs(type(content) == "table" and content or {}) do
		if type(key) == "string" and string.find(key, GAME.LockEnd) and tonumber(value) then
			ends[string.find(key, "First") and 1 or string.find(key, "Second") and 2 or 3] = tonumber(value)
		end
	end
	return ends
end

function Guide.say(text, shut, timer) -- napíše to na kartu i na kapsli; shut = nil znamená, že zámek není znát
	Guide.shut = shut
	-- kapsle je široká podle toho, co v ní je
	local name, aside = math.min(width(U.goal.Text, 14, BOLD), 160), (shut ~= nil and 24 or 0) + (timer and 30 or 0)
	local wide = math.ceil((48 + math.max(name + aside, width(text, 13, BOLD) + 20) + 14) / 8) * 8
	VIEW.way.w, VIEW.way.bean[1] = wide, 24 - wide / 2
	if view == "way" then
		A.w.to, A.nx.to = wide, 24 - wide / 2
	end
	for i, row in ipairs(U.routes) do
		local right = i == 1 and row.right or wide - 14
		row.text.Text, row.timer.Text, row.lock.Visible = text, timer or "", shut ~= nil
		row.lock.Position = UDim2.fromOffset(right - 14 - (timer and width(timer, 13, BOLD) + 4 or 0), row.top + 1)
		row.timer.Position = UDim2.fromOffset(right - 40, row.top)
	end
end
function Guide.stop()
	Guide.turn += 1
	Guide.target, Guide.path, Guide.gear, Guide.told = nil, nil, nil, nil
	Guide.arrows, Guide.brackets, Guide.shown, Guide.near = {}, {}, 0, false
	if Guide.folder then
		Guide.folder:Destroy()
		Guide.folder = nil
	end
end
local function build() -- vyrobí šipky, závorky kolem podstavce a sloup světla
	Guide.folder = make("Folder", workspace.CurrentCamera or workspace, { Name = FOLDER .. "Cesta" })
	Guide.arrows, Guide.brackets = {}, {}
	for i = 1, COUNT do
		Guide.arrows[i] = arrow(2)
	end
	for i = 1, 4 do
		Guide.brackets[i] = arrow(3)
	end
	Guide.beam = { mark(Vector3.new(0.55, 100, 0.55), C.gold, 1), mark(Vector3.new(2, 100, 2), C.gold, 0) }
	Guide.light = nil
end

-- Pětkrát za vteřinu: odkud kam, kudy a co napsat na kartu.
function Guide.think(target)
	if carried(target) then -- průvodce skončil
		Guide.stop()
		Mark.clear()
		Guide.say("neseš ho")
		me.carried = os.clock()
		return
	end
	local base = Map.bases[target.plot]
	if os.clock() - Map.when > (base and 15 or 0.3) then
		Map.scan()
		base = Map.bases[target.plot]
	end
	local stand = standFor(target)
	if not (base and (stand or os.clock() - Guide.began > 8)) then
		Guide.say("mapa se načítá")
		return
	end
	if not (Guide.folder and Guide.folder.Parent) then
		build()
	end
	local room = base.room -- když podstavec na mapě není vidět, dovede aspoň do správné základny
	local place, level = stand and stand.Position or Map.at(base, (room.a1 + room.a2) / 2, (room.b1 + room.b2) / 2, base.floors[1].podium), 1
	for i, floor in ipairs(base.floors) do
		level = math.abs(floor.podium - place.Y) < math.abs(base.floors[level].podium - place.Y) and i or level
	end
	target.level, target.goal = level, Vector3.new(place.X, base.floors[level].low, place.Z)
	if stand and not Guide.light then -- brainrot svítí i skrz zdi
		local model = modelAt(base.plot, stand, target)
		Guide.light = model and make("Highlight", Guide.folder, { Adornee = model, FillColor = C.gold, FillTransparency = 0.72, OutlineColor = C.cream, OutlineTransparency = 0.05 }) or nil
	end
	local root, humanoid, character = body()
	if not root then
		return
	end
	local route = Map.route(root.Position - UP * 2.8, base, level, target.goal, Guide.gear ~= nil and character:FindFirstChild(Guide.gear) ~= nil)
	local far = long(route.points, route.points[1])
	local near = (root.Position - place).Magnitude < (Guide.near and 14 or 11)
	if near and not Guide.near then
		Audio.play("cink", 0.6)
		buzz("UINotification")
	end
	Guide.path, Guide.near = route, near
	Guide.moved = Guide.moved or humanoid.MoveDirection.Magnitude > 0.1 -- hráč o nálezu ví a už jde

	-- zámek: zavřeno a za jak dlouho se otevře. Když lasery nejsou vidět, řekne to server.
	local stop = target.ends and (target.ends[route.shut and route.shut.level or 1] or target.ends[1])
	local ok, clock = pcall(workspace.GetServerTimeNow, workspace)
	local left = stop and stop - (ok and clock or os.time()) or 0
	local shut
	if route.known or left > 0 then
		shut = route.shut ~= nil or not route.known
	end
	Guide.say(
		near and "jsi u něj" or plural(math.floor(far + 0.5), "krok", "kroky", "kroků") .. (stand and (level == 1 and ", dole" or ", " .. level .. ". podlaží") or " k základně"),
		shut, shut and left > 0 and left < 3600 and math.ceil(left) .. " s" or nil
	)
end

function Guide.start(target)
	Guide.stop()
	Guide.target, Guide.began, Guide.moved, Guide.angle, me.carried = target, os.clock(), false, nil, nil
	Guide.say("mapa se načítá")
	local turn = Guide.turn
	local function going()
		return me.alive and Guide.turn == turn
	end
	task.spawn(function()
		local gear = Gear.take(going)
		if going() then
			Guide.gear = gear
			note("letaci gear", gear or "zadny")
			if gear then
				Audio.play("skok", 0.4)
				Guide.advise()
			end
		end
	end)
	task.spawn(function()
		while going() do
			local ok, problem = pcall(Guide.think, target)
			if not ok and not Guide.told then
				Guide.told = true
				note("CHYBA pruvodce", problem)
			end
			task.wait(0.2)
		end
	end)
end
function Guide.advise() -- krátká rada pod kartou, jakmile skončí animace
	if Guide.target and (view == "hit" or view == "way") and not Show.screen then
		tip(Guide.gear and "V ruce máš " .. Guide.gear .. ".\nLeť po šipkách." or "Jdi po šipkách,\ndovedou tě až k němu.", 5)
	end
end

-- Jeden snímek: šipky plynou k cíli, závorky se točí kolem podstavce, sloup světla dýchá a střelka na kartě ukazuje směr.
function Guide.step(now, dt)
	local path, target, camera = Guide.path, Guide.target, workspace.CurrentCamera
	if not (path and target and Guide.folder and camera) then
		return
	end
	local root = body()
	Guide.shown = math.clamp(Guide.shown + dt * 2.5, 0, 1)
	local points, eye = path.points, camera.CFrame.Position
	if root then
		points[1] = root.Position - UP * 2.8
	end
	local starts, total = { 0 }, 0
	for i = 2, #points do
		total += (points[i] - points[i - 1]).Magnitude
		starts[i] = total
	end
	local function at(s) -- místo na cestě, s = kolik kroků od hráče
		for i = 2, #points do
			if s <= starts[i] or i == #points then
				local whole = starts[i] - starts[i - 1]
				return points[i - 1]:Lerp(points[i], whole > 0 and math.clamp((s - starts[i - 1]) / whole, 0, 1) or 1)
			end
		end
		return points[1]
	end
	local shift = now * 11 % GAP
	local first = math.floor((total - 2.5 + shift) / GAP) * GAP - shift
	local gate = total - starts[path.inside]
	for i, item in ipairs(Guide.arrows) do
		local left = first - (i - 1) * GAP -- kolik zbývá od šipky k cíli; podle toho sedí na místě, i když hráč jde
		local s = total - left
		local alpha = left > 4 and math.clamp((s - 6) / 6, 0, 1) * math.clamp((left - 4) / 4, 0, 1) * math.clamp((COUNT - 1 - s / GAP) / 5, 0, 1) * (Guide.near and 0 or 0.9) * Guide.shown or 0
		if alpha < 0.02 then
			hide(item)
		else
			local place, forward = at(s), at(s + 1.3) - at(s - 1.3)
			forward = forward.Magnitude > 0.01 and forward.Unit or UP
			local up = UP
			if math.abs(forward.Y) > 0.7 then -- do patra: šipka se natočí ke kameře, jinak by byla vidět jen z hrany
				up = eye - place
			end
			up -= forward * up:Dot(forward)
			up = up.Magnitude > 0.01 and up.Unit or Vector3.new(0, 0, 1)
			local color = Guide.shut and left < gate and C.coral or C.leaf:Lerp(C.gold, math.clamp(1 - left / 90, 0, 1))
			aim(item, place + UP * 0.35, forward, up, 1 + math.clamp(((eye - place).Magnitude - 30) / 60, 0, 1.5), color, alpha)
		end
	end
	local goal = target.goal + UP * 0.5
	for i, item in ipairs(Guide.brackets) do
		local angle = now * 0.9 + i * math.pi / 2
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		aim(item, goal + out * (5.4 + 0.7 * math.sin(now * 4)), -out, UP, 1.15, C.gold, 0.92 * Guide.shown)
	end
	local thick = 0.5 + (eye - goal).Magnitude / 110 -- zdálky musí být vidět stejně dobře jako zblízka
	for i, object in ipairs(Guide.beam) do
		object.CFrame = CFrame.new(goal + UP * 64)
		if math.abs(object.Size.X - thick * (i == 1 and 1 or 3.4)) > 0.05 then
			object.Size = Vector3.new(thick * (i == 1 and 1 or 3.4), 100, thick * (i == 1 and 1 or 3.4))
		end
		object.Transparency = 1 - (i == 1 and 0.5 or 0.16) * (0.85 + 0.15 * math.sin(now * 3)) * Guide.shown
	end

	local ahead, look = at(math.min(16, total)) - points[1], camera.CFrame.LookVector
	if Vector3.new(ahead.X, 0, ahead.Z).Magnitude > 1.5 then
		local turn = math.deg(math.atan2(look.X, look.Z) - math.atan2(ahead.X, ahead.Z))
		local now_ = Guide.angle or turn
		Guide.angle = now_ + ((turn - now_ + 180) % 360 - 180) * (1 - math.exp(-dt * 12))
	end
end

---------------------------------------------------------------- pohyb: jeden snímek okna
local eyes = { x = 0, y = 0, change = 0, blink = 2, shut = 0 }
local function look(dt, now) -- kam se fazole dívá a kdy mrkne
	if held and held.what == "slider" then
		eyes.x, eyes.y = math.clamp((A.knob.x - 0.15) * 1.6, -0.4, 1), 1
	elseif typing then
		eyes.x, eyes.y = 1, 0.8
	elseif view == "run" then
		eyes.x, eyes.y = math.sin(now * 2.4), math.sin(now * 1.1) * 0.35
	elseif now > eyes.change then
		eyes.change = now + 1.4 + math.random() * 2.6
		eyes.x, eyes.y = math.random() * 2 - 1, (math.random() * 2 - 1) * 0.6
	end
	A.ex.to, A.ey.to = eyes.x, eyes.y
	eyes.blink -= dt
	if eyes.blink < 0 then
		eyes.blink = 1.8 + math.random() * 3.4
		eyes.shut = 0.16
	end
	eyes.shut = math.max(0, eyes.shut - dt)
end

local function step(dt)
	dt = math.min(dt, 0.1)
	me.dt = dt
	local now = os.clock()
	for _, s in ipairs(springs) do
		advance(s, dt)
	end
	local screen = gui.AbsoluteSize
	local k = me.base or 1

	-- kapsle
	local w, h = A.w.x, A.h.x
	U.holder.Size = UDim2.fromOffset(w, h)
	U.scale.Scale = k * math.max(A.pop.x, 0.02)
	local side = w * k / 2 + 6
	U.holder.Position = UDim2.fromOffset(math.clamp(A.px.x, side, math.max(side, screen.X - side)) + A.shake.x * k, math.clamp(A.py.x, 6, math.max(6, screen.Y - h * k - 8)))
	U.card.BackgroundColor3 = C.pine:Lerp(C.cocoa, A.tone.x)
	U.edge.Color = Color3.fromRGB(190, 255, 214):Lerp(C.gold, A.tone.x)
	U.comet.Transparency, U.comet.Color = 1 - A.glow.x * 1.6, C.lime:Lerp(C.gold, A.tone.x)
	if A.glow.x > 0.01 then
		U.orbit.Rotation = now * (view == "run" and 170 or 90) % 360
	end
	if U.glow then
		U.glow.Color, U.glow.Transparency = C.leaf:Lerp(C.gold, A.tone.x), 1 - A.glow.x * (0.5 + 0.18 * math.sin(now * 3.4))
	end

	-- stránky
	fade(Set, A.set.x * 1.25 - 0.25)
	fade(Run, A.run.x * 1.25 - 0.25)
	fade(Hit, A.hit.x * 1.25 - 0.25)
	fade(Way, A.way.x * 1.25 - 0.25)

	if Set.alpha > 0 then
		U.thumb.Position = UDim2.fromOffset(A.thumb.x, 2)
		U.fill.Size, U.knob.Position = UDim2.fromScale(math.clamp(A.knob.x, 0.02, 1), 1), UDim2.fromScale(math.clamp(A.knob.x, 0, 1), 0.5)
		U.knobScale.Scale, U.amountScale.Scale = A.grip.x, A.bump.x
		U.number.TextTransparency = typing and 1 or 1 - Set.alpha
		U.from.TextTransparency = U.number.TextTransparency
		U.input.TextTransparency, U.line.Visible = typing and 0 or 1, typing
	end
	if Run.alpha > 0 then
		local left = me.due and me.due() or 0
		if left <= 0 then
			me.waitFrom = nil
		elseif not me.waitFrom or left > me.waitFrom then
			me.waitFrom = left
		end
		A.wait.to = me.waitFrom and 1 - left / me.waitFrom or 0
		U.wait.Size, U.wait.BackgroundTransparency = UDim2.fromOffset((VIEW.run.w - 52) * math.clamp(A.wait.x, 0, 1), 1.6), 1 - math.clamp(A.wait.x * 12, 0, 1) * 0.7 * Run.alpha
		for i, wave in ipairs(U.waves) do
			local t = (now * 0.5 + i / 3) % 1
			wave.frame.Size, wave.stroke.Transparency = UDim2.fromOffset(52 + t * 116, 52 + t * 116), 1 - math.min(t * 5, 1) * (1 - t) * 0.16 * Run.alpha
		end
		local front, back = U.lines[Ticker.front], U.lines[3 - Ticker.front]
		local t = A.tick.x
		front.Position, front.TextTransparency = UDim2.fromOffset(0, (1 - t) * 15), 1 - math.clamp(t, 0, 1) * Run.alpha
		back.Position, back.TextTransparency = UDim2.fromOffset(0, -t * 15), 1 - math.clamp(1 - t * 1.6, 0, 1) * Run.alpha
		local live = type(Ticker.entry) == "function" and Ticker.entry()
		if live and U.lines[Ticker.front].Text ~= live then
			U.lines[Ticker.front].Text = live
		end
		if #Ticker.list > 1 and now - Ticker.at > (live and 3.4 or 2.4) or live == nil and #Ticker.list > 1 then
			Ticker.next()
		end
	end
	if Hit.alpha > 0 then
		U.rays.Rotation = now * 26 % 360
		if U.turn then
			spin(U.turn, now * 0.9)
		end
		if U.model then
			U.model.ImageTransparency = 1 - Hit.alpha
		end
	end

	A.lock.to = Guide.shut and 0 or 1
	for _, row in ipairs(U.routes) do
		if row.set.alpha > 0 then
			row.needle.Rotation = Guide.near and 180 or Guide.angle or 0
			row.shackle.Position = UDim2.fromScale((7 + 4.6 * A.lock.x) / 14, (5 - 0.8 * A.lock.x) / 14) -- otevřený zámek má oko stranou
			row.hasp.Color = C.coral:Lerp(C.lime, math.clamp(A.lock.x, 0, 1))
			row.body.BackgroundColor3 = row.hasp.Color
		end
	end

	-- tlačítko: široké FIND BRAINROT se přelije do kulatého STOP
	local stop = math.clamp(A.stop.x, 0, 1)
	U.button.Position, U.button.Size = UDim2.new(0.5, A.bx.x, 0, A.by.x), UDim2.fromOffset(A.bw.x, A.bh.x)
	U.button.Visible = A.btn.x > 0.01
	U.face.Position = UDim2.fromOffset(0, math.clamp(A.press.x, 0, 1.1) * 2.6)
	U.face.BackgroundColor3, U.lip.BackgroundColor3 = C.leaf:Lerp(C.coral, stop), C.stem:Lerp(C.brick, stop)
	fade(Btn, A.btn.x)
	fade(Stop, stop * A.btn.x)
	fade(Stop.off, (1 - stop * 1.7) * A.btn.x)
	local shine = (now - (me.shineFrom or now)) % 3.8 / 0.9
	U.shimmer.Visible = view ~= "run" and view ~= "mini" and shine < 1
	if U.shimmer.Visible then
		U.sweep.Offset = Vector2.new(shine * 2.4 - 1.2, 0)
	end
	U.lens.Rotation = view ~= "run" and shine < 1.4 and math.sin(shine * 9) * 9 * math.max(0, 1.4 - shine) or 0

	-- fazole
	look(dt, now)
	local rise, squash, turned = 0, math.sin(now * 2.6) * 0.022, 0
	if leap then
		local t = (now - leap.at) / leap.time
		if t >= 1 then
			leap, landing = nil, now
		else
			rise, squash, turned = leap.height * 4 * t * (1 - t), -0.16 * math.abs(1 - 2 * t), leap.turns * 360 * t
		end
	end
	if landing then
		local t = (now - landing) / 0.32
		if t >= 1 then
			landing = nil
		else
			squash = 0.24 * math.sin(t * math.pi) * (1 - t)
		end
	end
	U.bean.Position = UDim2.new(0.5, A.nx.x, 0, A.ny.x)
	U.beanScale.Scale = math.max(A.ns.x, 0.05)
	U.body.Size, U.body.Position = UDim2.fromOffset(32 * (1 + squash), 23 * (1 - squash)), UDim2.fromOffset(20, 20 - rise + 23 * squash / 2)
	U.body.Rotation = -16 + turned + (view == "run" and math.sin(now * 2.4) * 4 or 0)
	U.body.BackgroundColor3 = C.leaf:Lerp(C.gold, A.tone.x)
	U.beanEdge.Color = Color3.fromRGB(16, 66, 32):Lerp(Color3.fromRGB(122, 66, 8), A.tone.x)
	U.beanShadow.Size, U.beanShadow.BackgroundTransparency = UDim2.fromOffset(math.max(17 - rise * 0.4, 6), 3.4), math.clamp(0.6 + rise * 0.02 + A.hit.x, 0, 1)
	local happy = A.happy.x > 0.5
	local lid = eyes.shut > 0 and math.abs(eyes.shut / 0.08 - 1) or 1
	local tall = math.max(9.5 * lid, 1.4)
	for i, eye in ipairs(U.eyes) do
		local s = i == 1 and -1 or 1
		eye.eye.Visible, eye.smile.Visible = not happy, happy
		eye.eye.Position = UDim2.fromOffset(20 + s * 5.2 + A.ex.x * 1.1, 18.5 - s * 1.2 - rise + 23 * squash / 2 + A.ey.x * 0.6)
		eye.smile.Position = UDim2.fromOffset(20 + s * 5.6, 18 - s * 1.2 - rise + 23 * squash / 2)
		eye.eye.Size, eye.pupil.Size = UDim2.fromOffset(8, tall), UDim2.fromOffset(4.6, math.min(5.6, tall * 0.62))
		eye.pupil.Position = UDim2.new(0.5, A.ex.x * 1.5, 0.5, A.ey.x * 1.6 * lid)
		eye.pupil.Visible, eye.eye.BackgroundColor3 = lid > 0.35, lid > 0.35 and C.white or C.night
	end

	Guide.step(now, dt)
	if Show.screen and Show.step(now, U.holder.AbsolutePosition + U.holder.AbsoluteSize / 2 - Show.screen.AbsolutePosition) then
		open("hit") -- všechno se stáhlo do kapsle, ta se otevře jako karta
		A.pop.v = 6
		jump(12, 0.5, 1)
		Audio.play("cink", 0.6)
		Guide.advise()
	end

	-- bublina s radou
	if tipUntil > 0 and now > tipUntil then
		tipUntil, A.tip.to = 0, 0
	end
	if U.tip.Visible then
		U.tipScale.Scale = math.max(A.tip.x, 0.01)
		U.tip.Position = UDim2.new(0.5, 0, 0, h + 10)
		U.tip.Visible = A.tip.to > 0 or A.tip.x > 0.02
	end

	-- značka ve hře
	if Mark.board then
		local covered = Show.screen ~= nil -- za velkou animací a pod kapslí by jen překážela
		pcall(function()
			local spot, seen = workspace.CurrentCamera:WorldToViewportPoint(Mark.stand.Position + Vector3.new(0, 9, 0))
			local top, size = U.holder.AbsolutePosition - gui.AbsolutePosition, U.holder.AbsoluteSize
			covered = covered or seen and spot.X > top.X - 90 and spot.X < top.X + size.X + 90 and spot.Y - 40 < top.Y + size.Y
		end)
		Mark.size += ((covered and 0 or 1) - Mark.size) * (1 - math.exp(-dt * 14))
		Mark.board.Enabled = Mark.size > 0.03
		for _, scale in ipairs(Mark.scales) do
			scale.Scale = math.max(Mark.size, 0.03)
		end
		local bob = math.abs(math.sin(now * 3.2)) * 7
		Mark.flag.Position, Mark.arrow.Position = UDim2.new(0.5, 0, 0, 12 - bob), UDim2.new(0.5, 0, 0, 51 - bob)
	end

	for i = #bits, 1, -1 do
		local bit = bits[i]
		bit.age += dt
		if bit.age > bit.life then
			bit.piece:Destroy()
			table.remove(bits, i)
		else
			bit.vy += 640 * dt
			bit.vx *= math.exp(-1.5 * dt)
			bit.x += bit.vx * dt
			bit.y += bit.vy * dt
			bit.turn += bit.spin * dt
			bit.piece.Position, bit.piece.Rotation = UDim2.fromOffset(bit.x, bit.y), bit.turn
			bit.piece.BackgroundTransparency = math.clamp((bit.age - bit.life + 0.4) / 0.4, 0, 1)
		end
	end

	if view == "set" and not typing and not held and now - touched > 25 then
		open("mini") -- nikdo si nehraje s nastavením, ať nepřekáží
	elseif view == "hit" and Guide.path and not Show.screen and not held and now - touched > 5 then
		open("way") -- karta se sbalí, ať je vidět na cestu; klepnutím se zase otevře
	elseif me.carried and now - me.carried > 3 and (view == "hit" or view == "way") then
		me.carried = nil
		open("mini")
	end
end
track(RunService.RenderStepped:Connect(function(dt)
	local ok, problem = pcall(step, dt)
	me.ready = me.ready or ok
	if not ok and not me.stepError then
		me.stepError = true
		note("CHYBA okna", problem)
		warn("[SenzuFind] " .. tostring(problem))
	end
end))

local function arrange()
	local size = gui.AbsoluteSize
	me.base = math.clamp(math.min(size.Y / 440, size.X / 860), 0.8, 1.35)
	local place = type(S.place) == "table" and tonumber(S.place.x) and tonumber(S.place.y) and S.place or { x = 0.5, y = 0.04 }
	snap(A.px, place.x * size.X)
	snap(A.py, place.y * size.Y)
end

---------------------------------------------------------------- přepnutí serveru
local SWITCH_TIME = 25 -- za jak dlouho se hra při přepnutí serveru musí začít zavírat, jinak to nevyšlo (počítač)
local CLOSE_AFTER = 6 -- na mobilu se po téhle době hra zavře sama, teprve pak Roblox otevře nový server
local ANSWER_TIME = 9 -- jak dlouho čekat, jestli Roblox na vlastní přepnutí serveru vůbec zareaguje
local TRY_AGAIN = 20 -- když server nejde přepnout nijak, zkusí se to po téhle době celé znovu
local LIST_PAUSE = 21 -- Roblox dovolí 3 seznamy serverů za minutu
local requestFn = type(request) == "function" and request or type(http_request) == "function" and http_request or nil
local function running(id)
	return me.alive and me.turn == id and S.on
end
local function sleep(id, seconds)
	local begin = os.clock()
	while running(id) and os.clock() - begin < seconds do
		task.wait()
	end
	return running(id)
end

-- Seznam serverů je jen záloha, běžně jiný server vybírá Roblox (nikdy tak nevybere plný nebo zavřený).
local function nextServer(id)
	while running(id) do
		local free, age = {}, os.time() - (tonumber(S.listed) or 0)
		for _, server in ipairs(age < 60 and S.servers or {}) do
			if server[1] ~= game.JobId and not S.visited[server[1]] and server[2] <= server[3] - 2 then
				free[#free + 1] = server
			end
		end
		if #free > 0 then
			return free[math.random(#free)]
		elseif age < LIST_PAUSE then
			return false -- seznam ještě nejde stáhnout znovu, ať vybere Roblox
		end
		S.listed = os.time()
		save()
		local ok, body = limited(8, function()
			local url = "https://games.roblox.com/v1/games/" .. GAME.RootPlace .. "/servers/Public?sortOrder=Desc&excludeFullGames=true&limit=100"
			return requestFn and not S.viaGame and requestFn({ Url = url, Method = "GET" }).Body or game:HttpGet(url)
		end)
		local decoded, answer = pcall(function()
			return HttpService:JSONDecode(body).data
		end)
		S.servers = {}
		for _, server in ipairs(ok and decoded and type(answer) == "table" and answer or {}) do
			S.servers[#S.servers + 1] = { server.id, tonumber(server.playing) or 0, tonumber(server.maxPlayers) or 0 }
		end
		if #S.servers == 0 then
			S.viaGame = not S.viaGame -- příště druhou cestou
			return false
		end
	end
	return nil
end

local onPhone = UserInputService.TouchEnabled and not (type(identifyexecutor) == "function" and string.find(string.lower(tostring((identifyexecutor()))), "xeno", 1, true))
--[[ Způsoby, jak se dostat na jiný server:
       zmena  = vlastní přepnutí serveru v Robloxu, to samé, co dělá tlačítko Switch Server v menu hry; hra se nezavírá
       hra    = žádost o připojení ke hře jako z aplikace, server vybere Roblox
       zavrit = totéž, jen se hra zavře hned po první žádosti (mobil)
       misto  = totéž co hra, ale do stejného místa hry
       seznam = totéž, ale na přesný server ze seznamu
     Mimo zmena na mobilu Roblox žádost vyřídí, až když se běžící hra zavře, proto ji skript po chvíli zavře.
     takes = kolik vteřin způsob trvá, risk = jak často po něm hra asi nenaskočí, dokud se to neukáže doopravdy,
     asks = kolik žádostí o připojení pošle (Roblox počítá žádosti, takže po dvou se čeká déle). ]]
local PLANS = {
	zmena = { takes = 5, risk = 0.05, asks = 1, steps = { false } },
	hra = { takes = onPhone and 14 or 6, risk = 0.05, asks = onPhone and 2 or 1, steps = onPhone and { false, true } or { false } },
	zavrit = { takes = 9, risk = 0.12, asks = 1, steps = { true } },
	misto = { takes = 16, risk = 0.15, asks = onPhone and 2 or 1, steps = onPhone and { false, true } or { false } },
	seznam = { takes = 22, risk = 0.3, asks = onPhone and 2 or 1, steps = onPhone and { false, true } or { false } },
}
if hub.job ~= game.JobId then
	hub.job, hub.flight = game.JobId, 0
end
local signal = {} -- co Roblox o přepnutí hlásí
track(LocalPlayer.OnTeleport:Connect(function(state)
	signal.state, signal.at = state.Name, os.clock()
end))
track(TeleportService.TeleportInitFailed:Connect(function(_, result, message)
	signal.failed = (typeof(result) == "EnumItem" and result.Name or tostring(result)) .. " " .. tostring(message)
end))

local function join(plan, server, close)
	return trusted(function()
		if plan == "zmena" then
			--[[ Vynechávají se jen čtyři poslední servery. Seznam dřív s každým přepnutím rostl a Roblox nikde
			     neříká, kolik jich snese. ]]
			local seen, skip = {}, { game.JobId }
			for job, at in pairs(S.visited) do
				if job ~= game.JobId then
					seen[#seen + 1] = { job, tonumber(at) or 0 }
				end
			end
			table.sort(seen, function(a, b)
				return a[2] > b[2]
			end)
			for i = 1, math.min(#seen, 3) do
				skip[i + 1] = seen[i][1]
			end
			TeleportService:TeleportSwitchServer(skip)
			return
		end
		game:GetService("ExperienceService"):LaunchExperience(plan == "seznam" and { placeId = GAME.RootPlace, gameInstanceId = server[1] }
			or plan == "misto" and { placeId = game.PlaceId, gameIdToExclude = game.JobId }
			or { placeId = GAME.RootPlace, gameIdToExclude = game.PlaceId == GAME.RootPlace and game.JobId or nil })
		if close then
			task.wait(plan == "zavrit" and 1.5 or 0.7)
			game:Shutdown()
		end
	end)
end

-- Běží už skript na jiném serveru? Pak je tahle kopie na starém serveru zbytečná a nesmí mu nic přepnout pod rukama.
local function replaced()
	local stored = newest()
	if stored and type(stored.live) == "string" and stored.live ~= game.JobId and (tonumber(stored.serial) or 0) > S.serial then
		me.alive = false
		return true
	end
	return false
end

--[[ Který způsob teď? Ten, který vyjde nejlevněji: jak dlouho trvá a jak často po něm hra sama nenaskočila (to je
     nejdražší, protože ji pak musí otevřít hráč). Počítá se z toho, co se na tomhle zařízení opravdu stalo. ]]
local function choosePlan()
	local best, bestCost, now = nil, nil, os.time()
	for name, plan in pairs(PLANS) do
		local possible = name == "zmena" and game.GameId == GAME.Universe and not me.kicked or name == "hra" or name == "zavrit" and onPhone
			or name == "misto" and game.PlaceId ~= GAME.RootPlace or name == "seznam" and now - (tonumber(S.trap) or 0) < 1800
		if possible then
			local stat, off = S.stat[name] or { 0, 0 }, S.off[name]
			local cost = plan.takes + (stat[2] + plan.risk * 3) / (stat[1] + 3) * 240 + (me.failed[name] or 0) * 500
			if off and off[1] > now then
				cost += 1000 + (off[1] - now) / 1000
			elseif name == "seznam" then
				cost -= 500 -- Roblox vrací pořád ty samé servery, přesný server je jediná cesta ven
			end
			if not best or cost < bestCost then
				best, bestCost = name, cost
			end
		end
	end
	return best
end

-- Kdy se smí zase přepnout.
local function due()
	return math.max(math.ceil(S.hopAt + S.gap * (S.asks == 2 and 1.25 or 1)), S.rest) - os.time()
end

me.due = due
local function countdown() -- totéž pro druhý řádek okna
	local left = due()
	return left > 0 and (S.rest > os.time() and "čekám ještě " or "další za ") .. left .. " s" or "jdu na další"
end

-- Počká, jestli se hra začne přepínat. Vrací důvod, proč se to nepovedlo; když se to povede, hra se zavře a skript skončí tady.
local function await(id, seconds, patient)
	local stop = os.clock() + seconds
	while running(id) and os.clock() < stop do
		if signal.failed then
			return signal.failed
		elseif patient and signal.state and signal.state ~= "Failed" and not patient.extended then
			patient.extended, stop = true, os.clock() + SWITCH_TIME -- Roblox přepíná, jen to trvá
			hub.flight = stop
		end
		task.wait()
	end
	return "bez odpovedi"
end

local function hop(id)
	S.visited[game.JobId] = os.time()
	while running(id) and os.clock() < hub.flight do
		task.wait()
	end
	while running(id) and not replaced() do
		while running(id) and due() > 0 do
			task.wait(0.1)
		end
		if not running(id) then
			return
		end
		local plan, server = choosePlan(), nil
		if plan == "seznam" then
			server = nextServer(id)
			if server == nil then
				return
			elseif not server then
				plan, me.failed.seznam = "hra", (me.failed.seznam or 0) + 1 -- seznam teď nejde stáhnout, ať vybere Roblox
			end
		end
		local problem
		landed(0)
		for _, close in ipairs(PLANS[plan].steps) do
			S.hopAt, S.asks = os.time(), PLANS[plan].asks
			S.resume = { at = S.hopAt, from = game.JobId, to = server and server[1] or nil, plan = plan }
			arm()
			save()
			signal.state, signal.failed = nil, nil
			local patience = plan == "zmena" and ANSWER_TIME or close and 15 or onPhone and CLOSE_AFTER or SWITCH_TIME
			hub.flight = os.clock() + patience
			jump(14, 0.52)
			Audio.play("skok", 0.22)
			local ok, reason = join(plan, server or nil, close)
			if ok or reason == "timeout" then
				problem = await(id, patience, plan == "zmena" and {} or nil)
			else
				problem = tostring(reason)
			end
			if not running(id) or replaced() then
				return
			elseif not ok and reason ~= "timeout" or signal.failed then
				break
			end
		end
		-- hra pořád běží, takže to nevyšlo
		hub.flight = 0
		me.failed[plan] = (me.failed[plan] or 0) + 1
		S.resume = nil
		note("prepnuti nevyslo:", plan, problem)
		pcall(trusted, function()
			GuiService:ClearError() -- hláška Robloxu o nepovedeném přepnutí by zůstala přes celou obrazovku
		end)
		local crowded = string.find(string.lower(problem), "flood", 1, true) or string.find(string.lower(problem), "too many", 1, true) or string.find(problem, "429", 1, true)
		me.floods = crowded and (me.floods or 0) + 1 or 0
		Ticker.set({ crowded and "Roblox brzdí" or "přepnutí nejde", countdown }, C.honey)
		if crowded and me.floods <= 2 then -- moc připojení za sebou: Roblox chce chvíli klid, jiný způsob by dopadl stejně
			S.floor, S.gap = math.min(S.gap * 1.3, 60), math.clamp(S.gap * 1.5, 25, 120)
			S.rest = os.time() + math.min(45 * 2 ^ math.min(S.breaks, 3), 240)
			S.breaks += 1
			me.failed = {}
		else
			local off = S.off[plan] or { 0, 0 }
			S.off[plan] = { os.time() + math.min(900 * 4 ^ off[2], 86400), math.min(off[2] + 1, 6) } -- tady to nejde, chvíli to nezkoušet
			local tired = (me.failed.zmena or 0) + (me.kicked and 1 or 0) > 0 and (me.failed.hra or 0) > 0 and (not onPhone or (me.failed.zavrit or 0) > 0)
			if tired then
				me.failed = {}
				S.rest = os.time() + TRY_AGAIN
				Audio.play("ouha", 0.4)
			end
		end
		save()
	end
end

---------------------------------------------------------------- hledání
local function speed() -- kolik serverů za minutu
	local now, recent = os.time(), 0
	for i = #S.times, 1, -1 do
		if now - (tonumber(S.times[i]) or 0) > 300 then
			table.remove(S.times, i)
		else
			recent += 1
		end
	end
	local span = math.max(now - (S.times[1] or now), 20)
	return recent > 2 and (string.gsub(string.format("%.1f", (recent - 1) * 60 / span), "%.", ",")) .. " za minutu" or nil
end

local function present(target) -- vyplní kartu s nálezem
	local long = width(target.name, 15, BLACK) > 126
	U.goal.Text = target.name
	U.name.Text, U.letter.Text = target.name, string.match(target.name, utf8.charpattern) or "?"
	U.price.Text, U.income.Text = "$" .. money(target.price), "$" .. money(target.income) .. "/s"
	local y = long and 43 or 34
	U.name.Position = UDim2.fromOffset(77, long and 11 or 16)
	U.price.Position, U.income.Position = UDim2.fromOffset(77, y), UDim2.fromOffset(77 + width(U.price.Text, 21, ROUND) + 7, y + 4)
	U.where.Text = (target.mutation and target.mutation .. ", " or "") .. (target.owner ~= "?" and "má ho " .. target.owner or "na tomhle serveru")
	preview(target)
end

-- Je nález pořád na svém místě? nil = nejde zjistit.
local function stillThere(target)
	local content
	if S.mute < 2 then
		local ok, answer = limited(5, function()
			return ReplicatedStorage.Packages.Synchronizer[GAME.Ask]:InvokeServer(target.plot)
		end)
		content = ok and type(answer) == "table" and (type(rawget(answer, GAME.Cache)) == "table" and rawget(answer, GAME.Cache) or answer) or nil
	else
		local bases = fromLabels()
		content = bases and (bases[target.plot] or {})
	end
	if not content then
		return nil
	end
	target.ends = locks(content)
	for slot, record in next, listOf(content) do
		if tostring(slot) == target.slot and type(record) == "table" and tostring(record.Index) == target.index then
			return true
		end
	end
	return false
end

local function finish(target)
	S.on = false
	S.last = { name = target.name, price = target.price, income = target.income, at = os.time() }
	S.shown = type(S.shown) == "table" and S.shown.job == game.JobId and S.shown or { job = game.JobId, keys = {} }
	S.shown.keys[target.key] = true
	save()
	note("NALEZENO", target.name, "cena", money(target.price), "vydelek", money(target.income), target.mutation or "", "po", S.checked, "serverech")
	present(target)
	target.ends = locks(target.content)
	Mark.put(target)
	Guide.start(target) -- šipky a létací gear hned, nečeká se na animaci
	me.found = os.clock()
	buzz("UINotification")
	jump(16, 0.6, 1)
	if Show.start(target) then -- velká animace; kapsle se zatím sbalí a zezlátne
		open("mini")
		A.tone.to, A.glow.to, A.happy.to = 1, 1, 1
		task.delay(0.1, Audio.play, "nalez", 1)
	else
		open("hit")
		Audio.play("nalez", 1)
		burst(34)
		Guide.advise()
	end
	task.spawn(function() -- připomíná se, dokud si toho hráč nevšimne
		local mine = me.found
		for i = 1, 20 do
			task.wait(i == 1 and 9 or 6)
			if not me.alive or me.found ~= mine or view ~= "hit" and view ~= "way" or Guide.moved or (me.touched or 0) > mine then
				return
			end
			Audio.play("cink", 0.8)
			buzz("UINotification")
			jump(12, 0.5)
		end
	end)
	task.spawn(function() -- hlídá, jestli ho mezitím někdo neodnesl nebo majitel neodešel
		local mine, at, missing = me.found, os.date("%H:%M"), 0
		while missing < 2 do
			task.wait(6)
			if not me.alive or me.found ~= mine then
				return
			end
			local there = stillThere(target)
			missing = there == false and missing + 1 or 0
			if carried(target) then
				return -- má ho hráč sám
			end
		end
		if me.alive and me.found == mine then
			note("nalez zmizel", target.name)
			U.where.Text = "už tu není, našel jsem ho v " .. at
			Mark.clear()
			Guide.stop()
			Guide.say("")
			if view == "way" then
				open("hit")
			end
		end
	end)
end

local function search(id)
	if me.kicked then
		-- hra nepustila dovnitř (třeba ještě ukládá data z minulého serveru), rychlý návrat by dopadl stejně
		S.kicks = (tonumber(S.kicks) or 0) + 1
		S.rest = math.max(S.rest, os.time() + math.min(10 * 2 ^ S.kicks, 180))
		save()
		Ticker.set({ "hra mě odpojila", countdown }, C.honey)
		return hop(id)
	elseif game.GameId ~= GAME.Universe then
		Ticker.set({ "jdu do hry" })
		return hop(id)
	end
	Ticker.set({ S.checked > 0 and plural(S.checked, "server", "servery", "serverů") or "čtu základny", "čtu základny" })
	local function on()
		return running(id) and not me.kicked
	end
	local function hit(some) -- je v tom, co už přišlo, něco, co splní zadání?
		if (not prices or prices.version ~= game.PlaceVersion) and not me.readied then
			me.readied = true
			ready(some)
		end
		return #pick(some) > 0
	end
	local bases = read(on, false, hit)
	if not running(id) then
		return
	elseif me.kicked then
		return search(id)
	end
	local best = 0
	if bases then
		ready(bases)
		local finds, unknown, top = pick(bases)
		if unknown and prices and not me.reloaded then
			me.reloaded = true
			if loadPrices(unknown) then -- nový brainrot, který v uloženém ceníku ještě není
				finds, unknown, top = pick(bases)
			end
		end
		if not prices then
			local labels = read(on, true)
			if labels then
				finds, unknown, top = pick(labels)
			end
			note("cenik hry nejde precist, cedulky", labels and "ano" or "ne")
		end
		best = top
		S.checked += 1
		S.times[#S.times + 1] = os.time()
		save()
		S.kicks, S.blind = 0, 0
		if #finds > 0 and running(id) then
			return finish(finds[1])
		end
	else
		note("server nejde precist")
		S.blind = (tonumber(S.blind) or 0) + 1
		if S.blind >= 2 then -- dva servery za sebou nic neposlaly: nejspíš přepínám moc rychle
			S.gap, S.rest = math.clamp(S.gap * 1.3, 20, 120), os.time() + 25
		end
	end
	if not running(id) then
		return
	end
	local list = { plural(S.checked, "server", "servery", "serverů") }
	list[#list + 1] = best > 0 and "tady nejvíc $" .. money(best) or not bases and "tenhle nejde přečíst" or nil
	list[#list + 1] = countdown
	list[#list + 1] = speed()
	Ticker.set(list)
	hop(id)
end

local function start()
	me.turn += 1
	local id = me.turn
	paint()
	if not S.on then
		return
	end
	Mark.clear()
	Guide.stop()
	open("run")
	task.spawn(function()
		while running(id) do
			local ok, problem = xpcall(search, debug.traceback, id)
			if ok then
				return
			end
			warn("[SenzuFind] " .. tostring(problem))
			note("CHYBA", problem)
			Ticker.set({ "zkouším to znovu" }, C.honey)
			if sleep(id, 2) then
				pcall(hop, id)
			end
		end
	end)
end

---------------------------------------------------------------- ovládání
local NICE = { 1, 1.5, 2, 2.5, 3, 4, 5, 6, 7.5, 10 }
local function nice(value) -- nejbližší hezké číslo
	local power = 10 ^ math.floor(math.log10(value) + 1e-9)
	local best = 1
	for i, item in ipairs(NICE) do
		if math.abs(item - value / power) < math.abs(NICE[best] - value / power) - 1e-9 then
			best = i
		end
	end
	return NICE[best] * power
end
local function choose(value)
	value = math.clamp(value, 1, LIMIT)
	if value ~= S.min[S.kind] then
		S.min[S.kind] = value
		A.bump.x, A.bump.v = 1.1, 0
		paint()
		return true
	end
	return false
end
local function finger(input)
	return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end
local function same(input) -- patří pohyb prstu nebo myši k tomu, co zrovna držím?
	return held and (input == held.input or held.input.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)
end

local function pull(input) -- posouvá částku
	local part = math.clamp((input.Position.X - U.rail.AbsolutePosition.X) / math.max(U.rail.AbsoluteSize.X, 1), 0, 1)
	local range = STEPS[S.kind]
	if choose(math.clamp(nice(math.exp(math.log(range[1]) + part * (math.log(range[2]) - math.log(range[1])))), range[1], range[2])) then
		Audio.play("tuk", 0.4, 2 ^ (SCALE[math.floor(partOf(S.min[S.kind]) * 10 + 0.5) + 1] / 12 - 0.5))
		buzz("UIHover")
	end
end
track(U.slider.InputBegan:Connect(function(input)
	if finger(input) and view == "set" then
		held = { input = input, what = "slider" }
		touched = os.clock()
		A.grip.to = 1.25
		pull(input)
	end
end))
local function grab(input, what) -- okno jde odtáhnout za kterékoli místo kromě posuvníku a čísla
	if finger(input) and held and held.input == input and what ~= "window" then
		held.what = what -- kapsle pod tlačítkem dostala prst dřív než ono
	elseif finger(input) and not held then
		held = { input = input, what = what, x = input.Position.X, y = input.Position.Y, px = A.px.x, py = A.py.x, at = os.clock() }
		me.dragged, me.touched, touched = false, os.clock(), os.clock()
	end
end
-- Podržení fazole zkopíruje záznam: když něco zlobí, stačí ho někam vložit a poslat.
local function copyLog()
	local lines = {}
	for i = math.max(1, #Log - 60), #Log do
		lines[#lines + 1] = Log[i]
	end
	local ok = type(setclipboard) == "function" and pcall(setclipboard, "SenzuFind " .. VERSION .. "\n" .. table.concat(lines, "\n"))
	tip(ok and "Záznam je zkopírovaný, můžeš ho vložit do chatu." or "Tenhle executor neumí kopírovat.", 5)
	Audio.play(ok and "cink" or "ouha", 0.45)
	buzz("UINotification")
end
track(U.card.InputBegan:Connect(function(input)
	grab(input, "window")
	local mine = held
	if mine and mine.what == "window" and mine.input == input then
		task.delay(1, function()
			local at = U.bean.AbsolutePosition + U.bean.AbsoluteSize / 2
			if me.alive and held == mine and not mine.moved and (Vector2.new(mine.x, mine.y) - at).Magnitude < 22 * me.base then
				copyLog()
			end
		end)
	end
end))
track(UserInputService.InputChanged:Connect(function(input)
	if not same(input) then
		return
	end
	touched = os.clock()
	if held.what == "slider" then
		pull(input)
		return
	end
	local dx, dy = input.Position.X - held.x, input.Position.Y - held.y
	held.moved = held.moved or math.abs(dx) + math.abs(dy) > (held.what == "window" and 7 or 14)
	if held.moved then
		me.dragged = true -- tlačítko pod prstem se pak nespustí
		A.press.to = 0
		A.px.to, A.py.to = held.px + dx, held.py + dy
	end
end))
track(UserInputService.InputEnded:Connect(function(input)
	if not (held and (input == held.input or input.UserInputType == held.input.UserInputType)) then
		return
	end
	local was = held
	held = nil
	touched = os.clock()
	if was.what == "slider" then
		A.grip.to = 1
		save()
	elseif was.moved then
		local size, side = gui.AbsoluteSize, A.w.to * me.base / 2 + 6
		A.px.to = math.clamp(A.px.to, side, math.max(side, size.X - side))
		A.py.to = math.clamp(A.py.to, 6, math.max(6, size.Y - A.h.to * me.base - 8))
		S.place = { x = A.px.to / size.X, y = A.py.to / size.Y }
		save()
	elseif was.what == "window" and os.clock() - was.at < 0.6 then -- jen klepnutí na kapsli
		local at = U.bean.AbsolutePosition + U.bean.AbsoluteSize / 2
		local bean = (Vector2.new(was.x, was.y) - at).Magnitude < 20 * me.base
		if Show.screen then -- klepnutí velkou animaci přeskočí
			Show.stop()
			open("hit")
			Guide.advise()
		elseif view == "way" then
			open("hit")
		elseif view == "mini" or view == "hit" then
			open("set")
		elseif view == "set" and bean then
			open("mini")
		elseif not bean then
			return
		end
		jump(9, 0.36)
		Audio.play("tuk", 0.45, bean and 1.26 or 1)
		buzz("UIClick")
	end
end))

for name, kind in pairs(U.kinds) do
	track(kind.button.InputBegan:Connect(function(input)
		grab(input, "button")
	end))
	track(kind.button.Activated:Connect(function()
		touched = os.clock()
		if S.kind ~= name and view == "set" and not me.dragged then
			S.kind = name
			A.bump.x = 0.9
			paint()
			save()
			Audio.play("tuk", 0.5, name == "price" and 1 or 1.4983)
			buzz("UIClick")
		end
	end))
end

track(U.input.Focused:Connect(function()
	typing, touched = view == "set", os.clock()
	U.input.PlaceholderText = S.kind == "price" and "25B" or "100M"
end))
track(U.input.FocusLost:Connect(function()
	local text = U.input.Text
	typing, touched, U.input.Text, U.input.PlaceholderText = false, os.clock(), "", ""
	local value = amount(text)
	if value and value > 0 then
		choose(value)
		save()
		Audio.play("tuk", 0.5, 1.26)
	elseif string.find(text, "%S") then
		A.shake.v = 260
		Audio.play("ouha", 0.5)
		tip("Napiš třeba 25B nebo 500M", 5)
	end
	paint()
end))

track(U.press.InputBegan:Connect(function(input)
	if finger(input) and view ~= "mini" then
		grab(input, "button")
		A.press.to = 1
		Audio.play("klik", 0.5)
		buzz("UIClick")
	end
end))
track(UserInputService.InputEnded:Connect(function(input)
	if finger(input) then
		A.press.to = 0
	end
end))
track(U.press.Activated:Connect(function() -- jediné tlačítko: spustí hledání, nebo ho zastaví
	if view == "mini" or view == nil or me.dragged then
		return
	end
	touched, me.found = os.clock(), nil
	tipUntil, A.tip.to = 0, 0
	Show.stop()
	if S.on then
		S.on, S.resume = false, nil
		note("zastaveno")
		Audio.play("konec", 0.55)
		open("set")
	else
		S.on, S.checked, S.times = true, 0, {}
		me.failed = {}
		note("hledam", S.kind, money(S.min[S.kind]))
		Audio.play("start", 0.6)
		jump(16, 0.6, 1)
	end
	save()
	start()
end))

---------------------------------------------------------------- co se může stát kolem
-- Hra mě odpojila: jde se jinam. Když je to ban, skript hledání vypne, jinam by ho hra stejně nepustila.
local function dropped(text)
	if type(text) ~= "string" or text == "" or me.kicked or not me.alive then
		return
	end
	local low, code = string.lower(text), tonumber(string.match(text, "(%d%d%d)%D*$"))
	if code and code >= 768 and code < 800 or string.find(low, "teleport", 1, true) then
		signal.failed = signal.failed or S.resume and (code == 774 and "Flooded " or "") .. text or nil -- jen se nepovedlo přepnutí, hra běží dál
	elseif string.find(low, "banned", 1, true) or string.find(low, "exploit", 1, true) then
		note("BAN", text)
		me.kicked = text
		if S.on then
			S.on, S.resume = false, nil
			save()
			start()
		end
		open("set")
		tip("Hra hlásí ban, hledání jsem vypnul.", 60)
		Audio.play("ouha", 0.7)
	elseif S.on and not S.resume then
		note("odpojeno:", text)
		me.kicked = text
	end
end
task.spawn(function()
	trusted(function()
		track(GuiService.ErrorMessageChanged:Connect(dropped))
	end)
	local ok, text = trusted(function()
		return GuiService:GetErrorMessage() -- odpojit mohla dřív, než se skript načetl
	end)
	if ok then
		dropped(text)
	end
end)

pcall(function() -- po 20 minutách bez dotyku Roblox hráče odpojí a nález by byl pryč
	track(LocalPlayer.Idled:Connect(function()
		if S.on or view == "hit" or view == "way" then
			pcall(function()
				local user = game:GetService("VirtualUser")
				user:CaptureController()
				user:ClickButton2(Vector2.new())
			end)
		end
	end))
end)

-- Když hledám, nesmí server přepínat i starší skripty. A kdyby okno něco smazalo, udělá se nové.
task.spawn(function()
	while me.alive do
		if me.ready and not gui:IsDescendantOf(game) and not mount(gui) then
			hub.rescues = (hub.rescues or 0) + 1
			if hub.rescues <= 3 then
				note("okno zmizelo, spoustim se znovu")
				me.destroy()
				hub.fromQueue = "hlidac"
				task.spawn(loadstring(hub.source, "=SenzuFind"))
				return
			end
		end
		for _, name in ipairs(S.on and { "SenzuSteal", "BrainrotJoiner", "SenzuSkener" } or {}) do
			local other = type(env[name]) == "table" and env[name].instance
			if type(other) == "table" and other.alive then
				note("zastavuju", name)
				other.alive = false
				if type(other.destroy) == "function" then
					pcall(other.destroy)
				end
			end
		end
		task.wait(1)
	end
end)

function me.destroy()
	me.alive = false
	me.turn += 1
	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end
	Mark.clear()
	Show.stop()
	Guide.stop()
	if buzzer then
		buzzer:Destroy()
	end
	gui:Destroy()
end

---------------------------------------------------------------- start
track(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(arrange))
arrange()
paint()
snap(A.knob, A.knob.to)
snap(A.thumb, A.thumb.to)
local saved = save()
note("start", VERSION, me.how, S.on and "hleda" or "ceka", me.after or "")
task.spawn(Audio.load)
arm()
task.delay(12, function() -- podruhé pro jistotu: některé executory frontu po načtení hry vyprázdní
	if me.alive then
		hub.armed = nil
		arm()
	end
end)
task.delay(2, function() -- naskočil v pořádku
	if me.alive and me.ready then
		landed(0)
	end
end)
me.shineFrom = os.clock()
A.pop.to = 1
if S.on then
	open("run", true)
	A.pop.x = 0.85
	leap = { at = os.clock() - 0.26, height = 60, time = 0.52, turns = 0 } -- fazole dopadne z předchozího serveru
else
	open("mini", true)
	open("set")
	if me.auto then
		touched = os.clock() - 17 -- pustil se sám a nic nehledá: ukáže se a za chvíli se schová do fazole
	elseif not saved then
		tip("Tenhle executor neumí ukládat soubory, na dalším serveru se sám nezapnu.", 12)
	elseif not S.folder and S.starts <= 8 then
		tip("Dej mě do složky Autoexecute a budu se zapínat vždycky sám.", 11)
	end
end
start()
]====]

-- Chybu napíše přímo na obrazovku, aby se nestalo, že se po spuštění jen nic nestane.
local function tell(text)
	warn("[SenzuFind] " .. text)
	pcall(function()
		setclipboard(text)
	end)
	local places = {
		function()
			return gethui()
		end,
		function()
			return game:GetService("CoreGui")
		end,
		function()
			return game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui", 10)
		end,
	}
	for _, place in ipairs(places) do
		local shown = pcall(function()
			local parent = place()
			local gui, label = Instance.new("ScreenGui"), Instance.new("TextLabel")
			gui.DisplayOrder, gui.ResetOnSpawn = 10002, false
			label.AnchorPoint, label.Position, label.Size = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 50), UDim2.fromOffset(420, 80)
			label.BackgroundColor3, label.BorderSizePixel = Color3.fromRGB(38, 10, 14), 0
			label.Font, label.TextSize, label.TextWrapped = Enum.Font.GothamBold, 14, true
			label.TextColor3, label.Text = Color3.fromRGB(255, 130, 130), "SenzuFind: " .. text
			label.Parent = gui
			gui.Parent = parent
			task.delay(60, gui.Destroy, gui)
		end)
		if shown then
			return
		end
	end
end

local env = type(getgenv) == "function" and getgenv() or _G
env.SenzuFind = env.SenzuFind or {}
env.SenzuFind.source = SOURCE
local program, problem = loadstring(SOURCE, "=SenzuFind")
local ok = program ~= nil
if ok then
	ok, problem = pcall(program)
end
if not ok then
	if env.SenzuFind.instance then
		env.SenzuFind.instance.alive = false -- ať ho jde pustit znovu
	end
	local line, reason = string.match(tostring(problem), ":(%d+): (.*)$")
	tell("chyba při startu, pošli mi screenshot. " .. (line and "Řádek " .. line .. ": " .. reason or tostring(problem)))
end
