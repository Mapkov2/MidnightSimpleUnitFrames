-- Menu2 search query aliases: maps natural search wording to known pages and controls.
-- Data stays deterministic and side-effect free so localized search can reuse canonical terms.
local addonName, MSUF = ...
MSUF = MSUF or {}

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

local Data = M.SearchData or {}
M.SearchData = Data
local Lines = M.Lines
local KeySetFromWords = M.KeySetFromWords

-- Search query alias catalogue.
-- Expands human terms and common misspellings into the canonical search keywords used by the
-- index/query layer. This is declarative data; routing/rendering live in other search shards.
local ZERO_INDEX_ALIASES = KeySetFromWords [[
    debuff debuffs dispel dispels dispell dispellable dispelable cleansing cleanse decurse cure magic curse poison disease bleed
    stealable purge spellsteal aggro threat highlight highlights border borders glow overlay stripe priority
]]

-- Entries in Data.QUERY_ALIASES share immutable TermList tables across synonym
-- keys; callers extending an existing key should assign a new array rather than
-- mutating the returned table in place.
local function TermList(text, zeroIndex)
    local list = {}
    if zeroIndex then list[0] = false end
    for term in tostring(text or ""):gmatch("[^|]+") do
        list[#list + 1] = term
    end
    return list
end

local function AddAliasRow(aliases, line, sharedTerms, sharedLists)
    local keys, terms = line:match("^([^=]+)=(.*)$")
    local plain, zero
    for key in tostring(keys or ""):gmatch("[^|]+") do
        if ZERO_INDEX_ALIASES[key] then
            if not zero then
                zero = TermList(terms, true)
                sharedLists[zero] = true
            end
            aliases[key] = zero
        else
            if not plain then
                plain = sharedTerms[terms]
                if not plain then
                    plain = TermList(terms, false)
                    sharedTerms[terms] = plain
                    sharedLists[plain] = true
                end
            end
            aliases[key] = plain
        end
    end
end

local aliasRows = [[
evoker=empowered|empower|empowered casts|stage|stages|hold cast|release cast|quell|essence|augmentation|devastation|preservation
devastation|preservation=evoker|empowered|empower|empowered casts|essence
augmentation=evoker|empowered|empower|empowered casts|essence|ebon might
empower=empowered|empowered casts|stage|stages|hold cast|release cast
empowered=empower|empowered casts|stage|stages|hold cast|release cast
stage|stages=empowered|empowered casts|blink|castbar
demonhunter=demon hunter|dh|havoc|vengeance|disrupt|consume magic|devour|interrupt|kick|interrupt ready
dh=demon hunter|demonhunter|havoc|vengeance|disrupt|consume magic|devour|interrupt|kick|interrupt ready
havoc|vengeance=demon hunter|demonhunter|dh|disrupt|consume magic|interrupt|kick
devour=consume|consume magic|purge|dispel|disrupt|interrupt|kick|interrupt ready
consume=consume magic|devour|purge|dispel|interrupt|kick
disrupt=demon hunter|demonhunter|dh|interrupt|kick|focus kick|interrupt ready
kick|kicks=interrupt|interrupt ready|focus kick|counterspell|disrupt|pummel|rebuke|wind shear|mind freeze|muzzle|skull bash|spear hand strike|]] ..
[[counter shot|quell|silence
interrupt=kick|interrupt ready|focus kick|counterspell|disrupt|pummel|rebuke|wind shear|mind freeze|muzzle|skull bash|spear hand strike|]] ..
[[counter shot|quell|silence
interrupts=kick|interrupt|interrupt ready|focus kick
counterspell=interrupt|kick|interrupt ready|focus kick
pummel|rebuke|silence=interrupt|kick|interrupt ready
windshear=wind shear|interrupt|kick|interrupt ready
quell=evoker|interrupt|kick|interrupt ready
cast|casting=castbar|cast bar|spell name|channel
castbar=cast bar|casts|casting|spell name|channel
castbars=castbar|cast bar|casts|casting|spell name|channel
zauberleiste|zauberleisten=castbar|cast bar|casts|casting
level=level indicator|level text|show level|unit level|player level|target level|status icons|status indicator|indicator|anchor level|]] ..
[[level anchor|position level|level position|x offset|y offset
levels=level|level indicator|level text|show level|status icons|status indicator
lvl=level|level indicator|level text|show level
leveltext=level text|level indicator|show level|status icons|status indicator|anchor|position|x offset|y offset
levelindicator=level indicator|level text|show level|status icons|status indicator|anchor|position|x offset|y offset
statusindicator=status indicator|status icons|indicator|level indicator|level text|enabled|anchor|size|layer|x offset|y offset
statusindicators=status indicators|status icons|indicator|level indicator|level text|enabled|anchor|size|layer|x offset|y offset
indicator=indicators|status icons|status indicator|selected indicator|level indicator|group status and indicators|group indicators
indicators=indicator|status icons|status indicators|selected indicator|level indicator|group status and indicators|group indicators
turn=enable|disable|show|hide|enabled|disabled|visible|hidden
off=disable|hide|disabled|hidden
onoff=enable|disable|show|hide|enabled|disabled
greyed|grayed=disabled|locked|shared setting|unit auras|custom caps|max buffs|max debuffs
showbuffs=show buffs|unit auras|display|shared setting|custom caps|max buffs
maxbuffs=max buffs|buff cap|caps & icons|hide buffs|custom caps
customcaps=custom caps|caps & icons|max buffs|max debuffs|unit override
positioning=position|positions|move|edit mode|x offset|y offset|anchor|anchoring
background=bar background tint|background tint|background opacity|background alpha|backdrop|bg|bar colors|transparency|alpha|unitframe colors
backgrond|backgroud|backround|bakground|hintergrund|backdrop=background|bar background tint|background tint|bg
bg=background|bar background tint|background tint|background opacity|background alpha
alpha=opacity|transparency|fade|background alpha|in combat|out of combat
manaleiste=power bar|mana bar|resource bar
opacity=alpha|transparency|fade|background opacity|in combat|out of combat
transparent=transparency|alpha|opacity|fade
transparency=alpha|opacity|fade|background
fade=alpha|opacity|transparency|range fade|out of range
fades|faded=fade|alpha|opacity|range fade|out of range
range=range fade|out of range|range alpha|range check|distance|distance check
rangeindicator|distanceindicator|entfernungsanzeige|reichweitenanzeige=color by melee range|melee range to target|combat crosshair|range fade
healthbarcolor|healthbarcolour|lebensbalkenfarbe|gesundheitsbalkenfarbe=health bar color|unified bar color|unit frame coloring
rangecheck=range check|range fade|out of range|distance check|unit frame range check|out of range alpha|range fade affects
rangechecker|distancecheck=range check|range fade|out of range|distance check|unit frame range check
distance=range|range fade|out of range|range check|distance check|alpha
outofrange=out of range|range fade|range alpha|range check|distance
check=range check|range fade|out of range|distance check|ready check|version check
checker|checking=check|range check|range fade|out of range
reichweite|reichweiten=range|range fade|out of range|range check|distance
reichweitencheck=range check|range fade|out of range|distance check
entfernung=distance|range|range fade|out of range|range check
ausserhalb=out of range|range fade|range check
misc=miscellaneous|global style|tooltips|blizzard frames|language|startup
miscellaneous=misc|global style|tooltips|blizzard frames|language|startup
verschiedenes=misc|miscellaneous|global style|tooltips|blizzard frames|language|startup
move|moving=edit mode|position|positions|drag|x offset|y offset|anchor|anchoring
drag=edit mode|move|position|x offset|y offset
position=positions|move|edit mode|x offset|y offset|anchor|anchoring
positions=position|move|edit mode|x offset|y offset|anchor|anchoring|reset positions
anchor=anchoring|position|move|attach|global anchor|custom anchor
anchoring=anchor|position|move|attach|global anchor|custom anchor
unitframe|unitframes=unit frame|unit frames|player frame|target frame|focus frame|focus target frame|boss frame|frame basics|anchoring|edit mode
unitfram|unitfrme=unitframe|unit frame|unit frames|frame basics|anchoring|edit mode
player=player frame|playerframe
target=target frame|targetframe
focus=focus frame|focusframe
focustarget=focus target frame|focus target|ft frame
pet=pet frame|petframe
pettarget=pet target frame|pettarget|pet target|pet target position
fram=frame|unit frame|frames|frame basics
frame=unit frame|frames|unitframe|frame basics
frames=unit frames|unitframe|frame basics|edit mode
playerframe=player frame|move player frame|drag player frame|player position|unit frame|frame basics|anchoring|edit mode
targetframe=target frame|move target frame|drag target frame|target position|unit frame|frame basics|anchoring|edit mode
focusframe=focus frame|move focus frame|drag focus frame|focus position|unit frame|frame basics|anchoring|edit mode|focus kick
focustargetframe=focus target frame|move focus target frame|drag focus target frame|focus target position|unit frame|frame basics|anchoring|edit mode
petframe=pet frame|move pet frame|drag pet frame|pet position|unit frame|frame basics|anchoring|edit mode
bossframe=boss frame|boss frames|unit frame|boss layout
arenaframe=arena frame|arena frames|unit frame|arena layout
arenaframes=arena frame|arena frames|unit frame|arena layout|arena preview
bossframes=boss frame|boss frames|unit frame|boss layout|boss preview
size=width|height|scale|frame basics|frame scaling
resize=size|width|height|scale|frame basics|frame scaling
bigger|smaller=size|scale|width|height|font size
big=bigger|size|scale|width|height|font size
small=smaller|size|scale|width|height|font size|text size|icon size
scale=size|frame scaling|menu scale|ui scale
smooth|smoothfill=smooth fill|smooth health fill|smooth power bar|bar animation|soft fill|fluid fill|weiche fuellung
softfill|fluidfill|fuellung|fuellen=smooth fill|smooth health fill|smooth power bar|bar animation|weiche fuellung
roundup|rounddown|aufrunden=round up duration text|duration text
rounded=rounded texture|rounded frame texture|rounded frames|round corners|unit frames|group frames|power bars|mouseover highlights|bars
round=rounded|rounded texture|rounded frames|round corners|corners|bars
corners=rounded|rounded texture|rounded frames|round corners|frame corners|bars
corner=corners|rounded|round corners|frame corners
roundedframes=rounded frames|rounded frame texture|rounded texture|unit frames|group frames|bars
roundedtexture=rounded texture|rounded frame texture|rounded frames|bars
rund|runde|abrunden|abrundung|abgerundet|abgerundete|abgerundeten=rounded|rounded frames|round corners|rounded texture|bars
kanten|ecken=corners|rounded|round corners|rounded frames|bars
einschalten|anschalten|aktivieren=enable|turn on|on|show
ausschalten|abschalten|deaktivieren=disable|turn off|off|hide
weich|weiche|weichen|sanft|sanfte=smooth fill|smooth health fill|smooth power bar|soft fill|weiche fuellung
fluessig|fluessige=smooth fill|smooth health fill|smooth power bar|fluid fill|weiche fuellung
relleno|llenado|suave|remplissage|riempimento|preenchimento=smooth fill|soft fill|fluid fill|bar animation
fluido|fluida|fluide=smooth fill|fluid fill|bar animation
animacion|animacao=bar animation|smooth fill
doux|douce|morbido|morbida=smooth fill|soft fill|bar animation
hp=health|health text|health bar|leben
health=hp|health text|health bar|life|leben
gesundheit=health|hp|leben
ping|pings|pingen|pinge=ping|pings|native player resource pings
leben=health|hp|health bar|health text
name|names=name text|text|font|name shortening
shorten|shortened|shortens|shortening|truncated|kuerzen|gekuerzt|namenskuerzung|namenskurzung|kuerzung=name shortening|short names|]] ..
[[truncate names|max name length
override|overrides=custom settings|font override|scope override|group frame override|shared changes
fontoverride=font override|custom font settings|name shortening|shared changes
scopeoverride=scope override|font override|custom settings|shared changes
groupoverride=group frame override|font override|group frames|name shortening
text=font|fonts|name text|health text|power text|spell name
font=fonts|text|font size|outline|shadow
fonts=font|text|font size|outline|shadow
mana=power|power bar|alternative mana|alt mana
power=mana|power bar|class resources|resource
resource|resources=class resources|classpower|power|combo points|essence
profile=profiles|import|export|copy profile|spec profiles|wago
profiles=profile|import|export|copy profile|spec profiles|wago
import=profiles|profile|import string|wago
export=profiles|profile|export string|copy profile|wago
wago=profiles|import|export|profile string
reload=refresh|apply|not updating|profile|reset
reset=reset positions|factory reset|profile reset|profiles
broken=not updating|reset positions|profile reset|reload|factory reset
broke=broken|not updating|reset positions|profile reset|reload
bugged=broken|not updating|reload|reset positions
wrong=not updating|colors|profile|reset
missing=not visible|hidden|invisible|gone|load conditions
gone=missing|not visible|hidden|invisible
invisible=not visible|hidden|alpha|transparency|range fade
hidden=hide|show|enable|disable|not visible
show=enable|visible|not hidden
hide=disable|hidden|not visible
disabled|enabled=enable|show|frame basics
offscreen=reset positions|move|edit mode|position
overlap=text layer|position|anchor|offset|frame level
overlapping=overlap|text layer|position|anchor|offset
lag|fps=performance|auras|cooldown|filters
bad=wrong|broken|performance|lag|fps
performance=auras|cooldown|filters|range fade
combat=combat lockdown|in combat|out of combat|alpha|settings
lockdown=combat lockdown|combat|protected frames|reload
raidframes=group frames|groupframes|raid frames|raid frame|raid|party|layout|group layout|anchoring|move raid frames|disable raid frames|]] ..
[[hide raid frames|turn off raid frames|raid frames off
partyframes=group frames|groupframes|party frames|party frame|party|raid|layout|group layout|anchoring|move party frames|disable party frames|]] ..
[[hide party frames|turn off party frames|party frames off
gruppenframes|group|groupframes=group frames|party|raid|layout|disable group frames|hide group frames|turn off group frames
raid=group frames|groupframes|raid frames|raid frame|layout|party|anchoring|move raid frames|disable raid frames|hide raid frames|]] ..
[[turn off raid frames|raid frames off
party=group frames|groupframes|party frames|party frame|layout|raid|anchoring|move party frames|disable party frames|hide party frames|]] ..
[[turn off party frames|party frames off
tank|tanks=tank role|show tank power|tank power|tank power bar|role power|group frames
healer|healers=healer role|show healer power|healer power|healer power bar|healer mana|role power|group frames
dps|damager|damage=damage role|damager role|show dps power|show damager power|dps power|damager power|dps power bar|role power|group frames
debuff=debuffs|auras|aura|buffs|dispellable debuffs|dispel border|dispel overlay|debuff stripe|magic|curse|poison|disease|any debuff
debuffs=debuff|auras|aura|buffs|dispellable debuffs|dispel border|dispel overlay|debuff stripe|magic|curse|poison|disease|any debuff
buff=buffs|auras|aura|debuffs
buffs=buff|auras|aura|debuffs
aura=auras|buffs|debuffs|cooldown|aura filters
auras=aura|buffs|debuffs|cooldown|aura filters
hot=hots|healer buffs|own buffs|aura indicators|group buffs
hots=hot|healer buffs|own buffs|aura indicators|group buffs
own|personal=only mine|own buffs|own debuffs|player only|aura filters
spellid|spellids=spell id|aura blacklist|aura filters
bossdebuff|bossdebuffs=boss debuffs|raid debuffs|aura filters
dispel=dispel border|dispel overlay|dispellable debuffs|dispel border detects|any dispel-type debuff|any debuff|magic|curse|poison|disease|]] ..
[[cleanse|decurse|group status and indicators|group indicators|highlight borders
dispels=dispel|dispel border|dispel overlay|dispellable debuffs|magic|curse|poison|disease
dispell=dispel|dispel border|dispel overlay|dispellable debuffs|cleanse|decurse
dispellable=dispellable debuffs|dispel border detects|dispellable by me|any dispel-type debuff|magic|curse|poison|disease
dispelable=dispellable|dispellable debuffs|dispel border detects
cleansing=cleanse|dispel|dispellable debuffs|magic|curse|poison|disease
cleanse=dispel|dispellable debuffs|magic|curse|poison|disease
decurse=curse|dispel|dispellable debuffs
cure=cleanse|dispel|poison|disease|dispellable debuffs
magic=dispel|dispellable debuffs|dispel border detects|dispel test type
curse=dispel|decurse|dispellable debuffs|dispel border detects|dispel test type
poison|disease=dispel|cleanse|dispellable debuffs|dispel border detects|dispel test type
bleed=debuff|any debuff|dispel test type
stealable=auras|buffs|purge|dispel|spellsteal|purge border|offensive dispel
purge=dispel|stealable|auras|buffs|purge border|spellsteal|offensive dispel
spellsteal=stealable|purge|purge border|offensive dispel|buffs
pandemic=colors|auras|cooldown text|debuffs|timer
timer=cooldown text|aura timers|cast time|combat timer
cooldown=cooldown text|cooldown swipe|aura timers|interrupt ready
cooldowns=cooldown|cooldown text|cooldown swipe|aura timers|interrupt ready
blacklist=ignore list|global ignore list|hide aura|hide buff|hide debuff|unit auras|aura filters
ignore=ignore list|global ignore list|blacklist|hide aura|hide buff|hide debuff|unit auras
absorb=absorbs|absorb display|heal prediction|health
absorbs=absorb|absorb display|heal prediction|health
heal=heal prediction|incoming heals|health|healer
aggro=threat|aggro|aggro border|highlight borders|indicators|highlight priority
threat=aggro|threat border|highlight borders|indicators|highlight priority
blizzard|default|blizzardframes=blizzard frames|default frames|hide blizzard|disable blizzard
unlock=edit mode|move|drag|frames unlocked|lock frames
locked=edit mode|move|drag|frames locked|lock frames|disabled|shared setting|custom caps
solo=show solo|show player solo|party frames solo|group frames
self=player|show player|hide player|party frames
tooltip=tooltips|unitframe tooltips|group frame tooltips|mouseover tooltip
tooltips=tooltip|unitframe tooltips|mouseover tooltip
language=locale|localization|translation|sprache
sprache=language|locale|localization|translation
click=click cast|clickthrough|click-through|mouse|mouseover|target modifier
clickcast=click cast|click casting|mouse|targeting
clickthrough=click-through|click through|mouse|unitframe tooltips
mouseover=mouse|mouseover highlight|tooltip|click cast|targeting
menu=dashboard|menu scale|ui scale|search|support
window=menu|dashboard|reset positions|ui scale
ui=ui scale|menu scale|dashboard
unit|units=unit frame|unit frames|unitframe|frame basics
einheit=unit|unit frame|unitframe
einheiten=unit|unit frames|unitframe
einheitenfenster=unit frame|unitframe|frames
spieler=player|player frame|playerframe
spielerframe=player frame|playerframe|unit frame
ziel=target|target frame|targetframe
zielframe=target frame|targetframe
zielziel=target of target|targettarget|tot
tot=target of target|targettarget|target target
targettarget=target of target|tot|target target
fokusziel|focusziel|ft=focus target|focustarget|focus target frame
fokus=focus|focus frame|focusframe|focus kick
fokusframe=focus frame|focusframe|focus kick
begleiter|haustier=pet|pet frame|petframe
enable=show|visible|frame basics|aktivieren
disable=hide|hidden|frame basics|deaktivieren
visible=show|enable|sichtbar
aktivieren=enable|show|visible
deaktivieren|abschalten=disable|hide|hidden
anzeigen=show|visible|enable
ausblenden=hide|hidden|disable
ausgegraut=disabled|locked|shared setting|custom caps|unit auras
grau=disabled|locked|shared setting
sichtbar=visible|show|enable
unsichtbar=invisible|hidden|alpha|transparency
versteckt=hidden|hide|disable
verschieben=move|drag|position|edit mode|anchor
bewegen=move|drag|position|edit mode
ziehen=drag|move|edit mode
verankern|anker=anchor|anchoring|position
koordinaten=x offset|y offset|position|anchor
editmode=edit mode|move|drag|position
loadconditions=load conditions|visibility|show|hide
breite=width|size|resize|frame basics
hoehe=height|size|resize|frame basics
groesse=size|resize|scale|width|height
abstand|abstaende|abstände|luecke|lücke=spacing|gap|padding|offset|x offset|y offset|layout
spacing|gap=abstand|padding|offset|layout|group frames|auras
deckkraft|transparenz|durchsichtig|durchsichtigkeit=opacity|alpha|transparency|fade|in combat|out of combat
gegner|feind|feindlich|enemy|enemies=target|boss|arena|hostile|debuffs|target frame|boss frames
kampf|infight|imkampf=combat|in combat|out of combat|visibility|load conditions
gesundheitstext|hptext=health text|hp text|health|text|fonts
ressourcentext|manatext|energietext=power text|mana text|power|text|fonts
symbol|symbole=icon|icons|status icons|minimap icon
actionbars|hotbar|hotbars|aktionsleisten|aktionsleiste=action bar|action bars|keybind|bar
datatexts|databars|datentext|datentexte=data bars|data texts|datatexts
nameplates|namensplaketten|plaketten=nameplate|name plate|name plates
autosell|selljunk|junk|schrott=auto-sell|vendor|gray|grey|junk|sell|repair
mousering|cursorring|mausring=cursor ring|mouse ring|cursor|crosshair
cooldowntracker|cdm=cooldown manager|cooldowns|tracked buffs|essential cooldowns
skalierung=scale|size|frame scaling|ui scale
layout=group frames|frame basics|growth|sorting|anchoring
sorting=sort|role order|group frames|layout
sortierung=sorting|role order|group frames|layout
growth=growth direction|layout|group frames
spalten=columns|layout|group frames
reihen=rows|layout|auras|group frames
rolle=role|role icon|sorting|tank|healer|dps
role=role icon|sorting|tank|healer|dps
groupnumber=group number|indicators|group frames
tank|dps=role icon|group status and indicators|group indicators|sorting
healer=role icon|healer buffs|group status and indicators|group indicators
healthbar=health bar|health|hp|bar colors
powerbar=power bar|power|mana|class resources
lebensbalken=health bar|health|hp
energieleiste=power bar|power|mana
manabar=mana|power bar|power
color=colors|bar colors|unitframe colors|class colors
colours=colors|color|bar colors
farbe|farben=colors|color|bar colors|class colors
klassfarbe|klassenfarbe|klassenfarben|classcolour|classcolor=class color|class colors|health color
reaction=reaction color|npc type colors|colors
npc=npc type colors|reaction color|colors
highlight=highlights|mouseover highlight|highlight borders|dispel highlight|aggro border|target border|focus highlight|highlight priority|colors|bars
highlights=highlight|highlight borders|dispel highlight|aggro border|target border|focus highlight|highlight priority|mouseover highlight
border=borders|highlight borders|frame outline|dispel border|aggro border|purge border|target border|focus highlight|group border
borders=border|highlight borders|frame outline|dispel border|aggro border|purge border|target border|focus highlight|group border
glow=focus glow|highlight borders
overlay=dispel overlay|unitframe dispel overlay|overlay style|overlay opacity|health bar tint
stripe=debuff stripe|stripe edge|stripe height|stripe opacity|debuff filter
priority=highlight priority|dispel priority|aggro priority|target priority|focus priority
fontsize=font size|text size|fonts|text
textsize=text size|font size|fonts|text
schrift=font|fonts|text|font size
schriftart=font|fonts|font family
schriftgroesse=font size|text size|fonts
namen=names|name text|name shortening
ueberschreiben|ueberschreibung=override|font override|custom settings
realm|server=realm names|name shortening|short names
truncate=name shortening|short names|max name length
nameshortening=name shortening|short names|truncate names|realm names
healthtext=health text|hp text|text|fonts
powertext=power text|mana text|text|fonts
nametext=name text|text|fonts|name shortening
stufe|stufen=level|level indicator|level text|show level|status icons
stufentext=level text|level indicator|show level|status icons|anchor|position
levelanzeige=level indicator|level text|show level|status icons|anchor|position
statusanzeige=status indicator|status icons|indicator|level indicator
portrait=portraits|portrait mode|class icon|2d portrait
portraits=portrait|portrait mode|class icon
avatar|portraet=portrait|portraits|class icon
portraitdeko=portrait decoration|modules|style
castbalken|zauberbalken=castbar|cast bar|casting
spell=spell name|castbar|auras|spell id
spellname=spell name|castbar|name shortening
interruptready=interrupt ready|focus kick|kick|castbar
kanal|kanalisieren=channel|channel ticks|castbar
unterbrechen=interrupt|kick|focus kick|interrupt ready
fokuskick=focus kick|interrupt|kick|castbar
stack=stacks|aura stack count|auras
stacks=stack|aura stack count|auras
stapel=stacks|stack|auras
cooldowntext=cooldown text|timer|auras
swipe=cooldown swipe|auras|cooldown
staerkungszauber=buffs|buff|auras
zauber=spell|auras|castbar|spell id
gruppe|gruppen|gruppenrahmen|gruppenfenster=group frames|groupframes|party|raid|layout|disable group frames|hide group frames|turn off group frames
raidframe=raid frames|raidframes|group frames|layout|disable raid frames|hide raid frames|turn off raid frames|raid frames off
partyframe=party frames|partyframes|group frames|layout|disable party frames|hide party frames|turn off party frames|party frames off
schlachtzug=raid|raid frames|group frames|disable raid frames|hide raid frames|turn off raid frames
myhtic=mythic|mythic plus|party frames|dungeon
mythicplus|mplus=mythic plus|party frames|dungeon|keystone
keystone|schluesselstein|schlüsselstein=mythic plus|party frames|dungeon
mythic=mythic raid|raid|group frames
readycheck|bereitschaft=ready check|status icons|group status and indicators|group indicators
statusicon|statusicons|statussymbole=status icons|status indicator|status indicators
resting|rested|ruhe|ruhesymbol=rested|resting|rest icon
kampfsymbol=combat icon|combat
gruppenleiter=leader icon
rollensymbol=role icon
marker=raid marker|markers|indicators
raidmarker=raid marker|marker|indicators
leader=leader icon|status icons|indicators
assist=assist icon|status icons|indicators
offline=offline icon|status icons|indicators
afk=afk icon|status icons|indicators
dead=dead icon|ghost|status icons|indicators
profil=profile|profiles|import|export
importieren=import|profiles|wago|profile string
exportieren=export|profiles|profile string
kopieren=copy profile|profiles|import|export
teilen=share profile|export|wago
backup=profiles|export|copy profile
restore=profiles|import|reset
minimap|minimapicon|minimapbutton=minimap icon|minimap button|miscellaneous
minikarte=minimap|minimap icon|miscellaneous
sound=sounds|target sound|target lost|miscellaneous
sounds=sound|target sound|target lost|miscellaneous
targetsound=target sound|target lost|sounds|miscellaneous
versioncheck=version check|miscellaneous|startup
menuscale=menu scale|dashboard|ui scale
uiscale=ui scale|dashboard|menu scale
unitauras=unit auras|auras|buffs|debuffs
globalstyle=global style|bars|fonts|colors|castbar|miscellaneous
standardframes=default frames|blizzard frames|hide blizzard
crosshair=combat crosshair|gameplay|melee range spell|range check
fadenkreuz=crosshair|combat crosshair|gameplay|melee range spell
melee=melee range spell|crosshair|range check
maus=mouse|mouseover|click cast|targeting
maustaste=mouse buttons|click cast|targeting
klick|klicken=click|click cast|clickthrough|targeting
heilung=heal|healer|click cast|mouseover
mouseoverheal=mouseover heal|click cast|healing
ruckelt|haengt=lag|fps|performance
langsam=slow|performance|lag|fps
cpu=performance|auras|cooldown
speicher=performance|auras|profiles
optimieren=performance|auras|fps
classpower=class resources|power|resource
classresourceshape|classpowershape|resourceshape=class resources|shape|class resource shape|combo point shape
combopointshape|combopointsshape=combo points|class resources|shape|class resource shape
playerpowershape|detachedpowershape|powerbarshape=player power shape|detached power bar|shape|class resources
orb|orbs|manaorb|powerorb|manaorbs|powerorbs|manaball|powerball|powersphere=player power shape|detached power bar|orb|orb size|power orb
connectedpowerbar|managedpowerbar|managedpowertext|classresourcepowerbar=class resources|detached power bar|power text|anchor to class resource|sync width
playerhpbar|duplicatehp|secondhp|secondhealth|classresourcehealth|classresourcehp=class resources|player hp bar|health text|foreground texture|]] ..
[[background texture|anchor|width mode|hp shape|follow player power|orb size|hp color|class color|dark mode|hp gradient|smooth fill|]] ..
[[use player hp text|shared text
playerhpshape|secondhpshape|duplicatehpshape|healthorb|hporb=class resources|player hp bar|hp shape|follow player power|round|crystal|orb|orb size
playerhpcolor|secondhpcolor|duplicatehpcolor|classresourcehpcolor=class resources|player hp bar|hp color|class color|dark mode|hp gradient|global color
healthduplicate|doppelhp|zweitehp|zweitehealth|lebenzweimal=class resources|player hp bar|second player hp bar|health text
shapepreset|shapepresets|stylepreset|stylepresets=class resources|shape|class resource shape|preset|clean dots|gems|hex pips|compact
cleandots|dots|dotpips=class resources|shape|class resource shape|circle|shape preset
gems|gemshape=class resources|shape|class resource shape|diamond|shape preset
hexpips|hexshape=class resources|shape|class resource shape|hex|shape preset
autofit|autofitpips|fitpips=class resources|width mode|auto fit pips|shape alignment
pipalignment|shapealignment|alignpips=class resources|shape alignment|class resource alignment
klassenressourcen|klassenressource=class resources|classpower|resource
combopoints=combo points|class resources|rogue
soulshards=soul shards|class resources|warlock
runen=runes|runic power|class resources
eclipse=eclipse|class resources|druid
stagger=stagger|class resources|brewmaster
]]

-- Later blocks add words to a key; they never replace its meaning. Assigning
-- used to swap "color" (bar, unit and class colors) for castbar terms.
local function MergeAliasTerms(aliases, key, terms, sharedTerms, sharedLists)
    local list = aliases[key]
    if not list then
        local cached = sharedTerms[terms]
        if not cached then
            cached = TermList(terms)
            sharedTerms[terms] = cached
            sharedLists[cached] = true
        end
        aliases[key] = cached
        return
    end
    if sharedLists[list] then
        local copy = {}
        if list[0] ~= nil then copy[0] = list[0] end
        for i = 1, #list do copy[i] = list[i] end
        list = copy
        aliases[key] = list
    end
    local seen = {}
    for i = 1, #list do seen[list[i]] = true end
    for term in tostring(terms or ""):gmatch("[^|]+") do
        if not seen[term] then
            seen[term] = true
            list[#list + 1] = term
        end
    end
end

-- Keep additions compact as well; expansion belongs to the first search.
local aliasAdditions = {}
local function AddAliasTerms(key, terms)
    aliasAdditions[#aliasAdditions + 1] = key
    aliasAdditions[#aliasAdditions + 1] = terms
end

local MAIL_INDICATOR_TARGET = { settingKey = "msufsuite.minimap.showMail" }
local ROUND_FRAMES = { settingKey = "bars.roundedFramesEnabled" }
Data.CONTROL_QUERY_TARGETS = {
    ["round frames"] = ROUND_FRAMES,
    ["rounded frames"] = ROUND_FRAMES,
    ["rahmen abrunden"] = ROUND_FRAMES,
    ["mail"] = MAIL_INDICATOR_TARGET,
    ["mail button"] = MAIL_INDICATOR_TARGET,
    ["mail indicator"] = MAIL_INDICATOR_TARGET,
    ["minimap mail"] = MAIL_INDICATOR_TARGET,
    ["show mail"] = MAIL_INDICATOR_TARGET,
    ["minimap show mail"] = MAIL_INDICATOR_TARGET,
    ["post"] = MAIL_INDICATOR_TARGET,
    ["postanzeige"] = MAIL_INDICATOR_TARGET,
    ["postknopf"] = MAIL_INDICATOR_TARGET,
    skin = { pageKey = "suite_skin" },
    ["new ping system"] = { settingKey = "general.playerResourcePingEnabled" },
    ["neues ping system"] = { settingKey = "general.playerResourcePingEnabled" },
    ["put a line at 35 percent mana"] = { pageKey = "classpower", controlSuffix = ".marks.add" },
    ["markierung bei 35 prozent mana"] = { pageKey = "classpower", controlSuffix = ".marks.add" },
    ["resource threshold"] = { pageKey = "classpower", controlSuffix = ".marks.add" },
    ["mana threshold"] = { pageKey = "classpower", controlSuffix = ".marks.add" },
    ["ressourcenmarkierung"] = { pageKey = "classpower", controlSuffix = ".marks.add" },
    ["mana markierung"] = { pageKey = "classpower", controlSuffix = ".marks.add" },
    ["show the mana cost of my next spell"] = { settingKey = "bars.manaUpcomingCost" },
    ["mana cost preview"] = { settingKey = "bars.manaUpcomingCost" },
    ["next spell mana cost"] = { settingKey = "bars.manaUpcomingCost" },
    ["manakosten des nächsten zaubers anzeigen"] = { settingKey = "bars.manaUpcomingCost" },
    ["manakosten vorschau"] = { settingKey = "bars.manaUpcomingCost" },
    ["manakosten"] = { settingKey = "bars.manaUpcomingCost" },
    ["five second mana regeneration rule"] = { settingKey = "bars.manaRegenPause" },
    ["five second rule"] = { settingKey = "bars.manaRegenPause" },
    ["mana per 5 seconds"] = { settingKey = "bars.manaRegenPause" },
    ["mana per five seconds"] = { settingKey = "bars.manaRegenPause" },
    ["mana per 5"] = { settingKey = "bars.manaRegenPause" },
    ["mp5"] = { settingKey = "bars.manaRegenPause" },
    ["mana pro 5 sekunden"] = { settingKey = "bars.manaRegenPause" },
    ["mana pro fünf sekunden"] = { settingKey = "bars.manaRegenPause" },
    ["mana alle 5 sekunden"] = { settingKey = "bars.manaRegenPause" },
    ["five-second rule"] = { settingKey = "bars.manaRegenPause" },
    ["5 second rule"] = { settingKey = "bars.manaRegenPause" },
    ["5 sekunden regel"] = { settingKey = "bars.manaRegenPause" },
    ["fünf-sekunden-regel"] = { settingKey = "bars.manaRegenPause" },
    ["fünfsekundenregel"] = { settingKey = "bars.manaRegenPause" },
    ["funfsekundenregel"] = { settingKey = "bars.manaRegenPause" },
    ["fsr"] = { settingKey = "bars.manaRegenPause" },
    ["mana return pulse"] = { settingKey = "bars.manaGainPulse" },
    ["manaregeneration tick"] = { settingKey = "bars.manaGainPulse" },
    ["mana tick"] = { settingKey = "bars.manaRegenStyle" },
    ["mana regen tick"] = { settingKey = "bars.manaRegenStyle" },
    ["mana tick style"] = { settingKey = "bars.manaRegenStyle" },
    ["mana per 5 seconds style"] = { settingKey = "bars.manaRegenStyle" },
    ["mana tick width"] = { settingKey = "bars.manaRegenSparkWidth" },
    ["mana tick glow"] = { settingKey = "bars.manaRegenSparkAlpha" },
    ["mana tick breite"] = { settingKey = "bars.manaRegenSparkWidth" },
    ["mana tick leuchten"] = { settingKey = "bars.manaRegenSparkAlpha" },
    ["fünf sekunden manaregeneration"] = { settingKey = "bars.manaRegenPause" },
    ["fünf sekunden regel"] = { settingKey = "bars.manaRegenPause" },
    ["show healer mana in the raid"] = { pageKey = "gf_layout", controlSuffix = ".field.healermanaenabled",
        querySettingKey = "gf_raid.healerManaEnabled" },
    ["track which healers are out of mana"] = { pageKey = "gf_layout", controlSuffix = ".field.healermanaenabled" },
    ["heilermana im raid anzeigen"] = { pageKey = "gf_layout", controlSuffix = ".field.healermanaenabled",
        querySettingKey = "gf_raid.healerManaEnabled" },
    ["welche heiler haben kein mana"] = { pageKey = "gf_layout", controlSuffix = ".field.healermanaenabled" },
    ["healer mana"] = { pageKey = "gf_layout", controlSuffix = ".field.healermanaenabled" },
    ["heilermana"] = { pageKey = "gf_layout", controlSuffix = ".field.healermanaenabled" },
    ["which paladin blessing should each class have"] = { pageKey = "gf_layout", controlSuffix = ".field.buffcoverageblessingpriorities" },
    ["welcher paladinsegen für welche klasse"] = { pageKey = "gf_layout", controlSuffix = ".field.buffcoverageblessingpriorities" },
    ["blessing priorities"] = { pageKey = "gf_layout", controlSuffix = ".field.buffcoverageblessingpriorities" },
    ["segensprioritäten"] = { pageKey = "gf_layout", controlSuffix = ".field.buffcoverageblessingpriorities" },
    ["prioritize tank blessings"] = { pageKey = "gf_layout", controlSuffix = ".field.buffcoverageblessingtank1" },
    ["segen für tanks priorisieren"] = { pageKey = "gf_layout", controlSuffix = ".field.buffcoverageblessingtank1" },
    ["set boss focus with right click"] = { settingKey = "boss.rightClickFocusInCombat" },
    ["boss mit rechtsklick als fokus setzen"] = { settingKey = "boss.rightClickFocusInCombat" },
    ["right click arena enemy during combat"] = { settingKey = "arena.rightClickFocusInCombat" },
    ["arenagegner im kampf fokussieren"] = { settingKey = "arena.rightClickFocusInCombat" },
    ["tracked buffs"] = { pageKey = "suite_cooldownManager" },
    ["received buffs"] = { pageKey = "suite_cooldownManager" },
    ["raid"] = { pageKey = "gf_layout" },
    ["schlachtzug"] = { pageKey = "gf_layout" },
    ["ridden mount"] = { settingSuffix = "tooltipDetails.unitMount" },
    ["mount"] = { settingSuffix = "tooltipDetails.unitMount" },
    ["nebenhand"] = { settingKey = "swingTimers.main.offhandLane" },
    ["2d portrait"] = { settingSuffix = ".portraitRender" },
    ["2d portraet"] = { settingSuffix = ".portraitRender" },
    ["2d porträt"] = { settingSuffix = ".portraitRender" },
    ["3d portrait"] = { settingSuffix = ".portraitRender" },
    ["3d portraet"] = { settingSuffix = ".portraitRender" },
    ["3d porträt"] = { settingSuffix = ".portraitRender" },
    ["3d model"] = { settingSuffix = ".portraitRender" },
    ["3d background"] = { settingSuffix = ".portraitBgEnabled" },
    ["3d rotation"] = { settingSuffix = ".portraitModelRotation" },
    ["3d drehung"] = { settingSuffix = ".portraitModelRotation" },
    ["kopf drehen"] = { settingSuffix = ".portraitModelRotation" },
    ["portrait rotation"] = { settingSuffix = ".portraitModelRotation" },
    ["3d hintergrund"] = { settingSuffix = ".portraitBgEnabled" },
    ["portrait backdrop"] = { settingSuffix = ".portraitBgEnabled" },
    ["portrait background opacity"] = { settingSuffix = ".portraitBgAlpha" },
    ["drachen spiegeln"] = { settingSuffix = ".portraitDragonFlip" },
    ["drachenspiegeln"] = { settingSuffix = ".portraitDragonFlip" },
    ["dragon flip"] = { settingSuffix = ".portraitDragonFlip" },
    ["zaehne zusammenbeissen"] = { settingKey = "bars.showIgnorePain" },
    ["zähne zusammenbeißen"] = { settingKey = "bars.showIgnorePain" },
    ["zahne zusammenbeissen"] = { settingKey = "bars.showIgnorePain" },
    ["mana vorschau"] = { settingKey = "bars.manaUpcomingCost" },
    ["mana preview"] = { settingKey = "bars.manaUpcomingCost" },
    ["profilvariante"] = { controlSuffix = ".variant.select" },
    ["profile variants"] = { controlSuffix = ".variant.select" },
    ["profile variant"] = { controlSuffix = ".variant.select" },
    ["profilsynchronisierung"] = { controlSuffix = ".sync.group.select" },
    ["profil synchronisieren"] = { controlSuffix = ".sync.group.select" },
    ["profile sync"] = { controlSuffix = ".sync.group.select" },
    ["profile synchronization"] = { controlSuffix = ".sync.group.select" },
    ["profile synchronisation"] = { controlSuffix = ".sync.group.select" },
    ["variante aufnehmen"] = { controlSuffix = ".variant.values.edit" },
    ["minimap button"] = { settingKey = "general.showMinimapIcon" },
    ["minimapbutton"] = { settingKey = "general.showMinimapIcon" },
    ["minimap icon"] = { settingKey = "general.showMinimapIcon" },
    ["minimapicon"] = { settingKey = "general.showMinimapIcon" },
    ["minimap symbol"] = { settingKey = "general.showMinimapIcon" },
    ["hide minimap icon"] = { settingKey = "general.showMinimapIcon" },
    ["hide minimap button"] = { settingKey = "general.showMinimapIcon" },
    ["minimap symbol ausblenden"] = { settingKey = "general.showMinimapIcon" },
    ["minimap icon ausblenden"] = { settingKey = "general.showMinimapIcon" },
    ["minikarte symbol"] = { settingKey = "general.showMinimapIcon" },
    ["hide blizzard frames"] = { settingKey = "player.useBlizzardFrame" },
    ["hide blizzard frame"] = { settingKey = "player.useBlizzardFrame" },
    ["where do i hide blizzard frames"] = { settingKey = "player.useBlizzardFrame" },
    ["how do i hide blizzard frames"] = { settingKey = "player.useBlizzardFrame" },
    ["blizzard frames ausblenden"] = { settingKey = "player.useBlizzardFrame" },
    ["blizzard frames verstecken"] = { settingKey = "player.useBlizzardFrame" },
    ["standardframes ausblenden"] = { settingKey = "player.useBlizzardFrame" },
    ["hide blizzard buff frame"] = { settingKey = "auras3.shared.hideBlizzardBuffFrame" },
    ["hide blizzard debuff frame"] = { settingKey = "auras3.shared.hideBlizzardDebuffFrame" },
    ["frames im kampf ausblenden"] = { settingKey = "player.loadCondHideInCombat" },
    ["im kampf ausblenden"] = { settingKey = "player.loadCondHideInCombat" },
    ["hide frames in combat"] = { settingKey = "player.loadCondHideInCombat" },
    ["hide in combat"] = { settingKey = "player.loadCondHideInCombat" },
    ["frames ausserhalb des kampfes ausblenden"] = { settingKey = "player.loadCondHideOutOfCombat" },
    ["ausserhalb des kampfes ausblenden"] = { settingKey = "player.loadCondHideOutOfCombat" },
    ["hide frames out of combat"] = { settingKey = "player.loadCondHideOutOfCombat" },
    ["wo kann ich die castbar verschieben"] = { settingKey = "general.castbarPlayerAnchorToUtility" },
    ["castbar verschieben"] = { settingKey = "general.castbarPlayerAnchorToUtility" },
    ["zauberleiste verschieben"] = { settingKey = "general.castbarPlayerAnchorToUtility" },
    ["move castbar"] = { settingKey = "general.castbarPlayerAnchorToUtility" },
    ["move my castbar"] = { settingKey = "general.castbarPlayerAnchorToUtility" },
}


local memberTargetGap = { settingKey = "gf_party.targetsSpacing" }
for _, phrase in ipairs({
    "target spacing", "target name spacing", "party target spacing", "member target spacing", "party member target spacing",
    "target frame spacing", "party member targets spacing", "party targets spacing", "member targets spacing",
    "party target gap", "zielabstand", "ziel abstand", "abstand der gruppenziele",
    "abstand der mitgliederziele", "ziele der mitglieder abstand", "abstand zwischen den zielen",
}) do
    Data.CONTROL_QUERY_TARGETS[phrase] = memberTargetGap
end
local memberTargets = { settingKey = "gf_party.targetsEnabled" }
for _, phrase in ipairs({ "party target frames", "party targets", "member targets", "party member targets", "ziele der mitglieder", "gruppenziele" }) do
    Data.CONTROL_QUERY_TARGETS[phrase] = memberTargets
end

local function Destination(key, phrases)
    local target = { settingKey = key }
    for phrase in phrases:gmatch("[^|]+") do Data.CONTROL_QUERY_TARGETS[phrase] = target end
end
-- Frame borders and aura icon borders share words. Match the frame control and its existing scope contract.
local function HighlightTargets(scope, en, de)
    local function Target(field, suffix, phrases)
        local target = { pageKey = "opt_bars", controlSuffix = ".highlight." .. suffix, querySettingKey = scope .. "." .. field }
        for _, phrase in ipairs(phrases) do Data.CONTROL_QUERY_TARGETS[phrase] = target end
    end
    Target("dispelOutlineMode", "border.mode.dispel.outline.mode", { en .. "dispel border", en .. "cleanse border", de .. "dispel rahmen" })
    Target("highlightPrioEnabled", "priority.enabled", { en .. "custom priority", en .. "dispel priority", de .. "dispel priorität" })
    Target("highlightBorderThickness", "border.thickness", { en .. "dispel border thickness", en .. "border highlight", de .. "dispel randdicke" })
end
HighlightTargets("general", "", "")
HighlightTargets("gf_party", "party ", "gruppe ")
HighlightTargets("gf_raid", "raid ", "raid ")
HighlightTargets("gf_mythicraid", "mythic raid ", "mythischer schlachtzug ")
-- Generic status searches should open an actual icon before listing its default size and offsets.
Destination("gf_party.roleIcon", "role icon|role icons|rollensymbol|rollensymbole")
Destination("gf_party.readyCheckIcon", "ready check|ready check icon|readycheck|bereitschaftscheck")
Destination("player.showRestingIndicator", "resting icon|rested icon|ruhesymbol")
-- Assist and Leader share showLeaderIcon, so only the control ID identifies the requested part.
local leader = { pageKey = "uf_player", controlId = "menu2.uf_player.unit.status.indicator.leader" }
for _, phrase in ipairs({ "leader icon", "group leader icon", "gruppenleiter" }) do
    Data.CONTROL_QUERY_TARGETS[phrase] = leader
end
Data.CONTROL_QUERY_TARGETS.gruppenziel = { pageKey = "gf_indicators", controlId = "menu2.gf_indicators.group.field.targetindicator" }
Destination("player.showHP", "health numbers|hp numbers|show health numbers|lebensanzeige|lebenspunkte anzeigen")
Destination("player.textCenter",
    "show percentage|health percentage|show health percentage|hp in percent|leben in prozent|lebenspunkte in prozent|prozent anzeigen")
Destination("player.showPowerBar", "remove mana|hide mana|hide mana bar|hide power bar|manaleiste ausblenden|mana ausblenden")
Destination("general.frameDefaults.nameFontSize", "shared frame font size")
Destination("player.hpBarAlpha", "durchsichtig|transparent health bar|health bar opacity|lebensbalken durchsichtig")
Destination("general.frameDefaults.cooldownDecimalSeconds",
    "remove decimals|hide decimals|no decimals|cooldown decimals|nachkommastellen ausblenden|ohne nachkommastellen")
Destination("msufsuite.actionbars.bar1Size", "bigger buttons|make buttons bigger|larger buttons|größere buttons|buttons größer|aktionsleisten größer")
Destination("msufsuite.battleRes.enabled", "battle res timer|combat res timer|brez timer|combat rest timer|kampfwiederbelebung")
Destination("gameplay.enableCombatTimer", "hide combat timer|show combat timer|kampfuhr ausblenden|kampfzeit ausblenden|kampftimer")
Data.CONTROL_QUERY_TARGETS["configure buffs and debuffs"] = { pageKey = "auras3_styling" }
Destination("msufsuite.nameplates.classColors", "nameplate class colors")
Destination("msufsuite.nameplates.enemySkinEnabled", "enable enemy nameplates")
Destination("msufsuite.nameplates.friendlySkinEnabled", "enable friendly nameplates")
Destination("msufsuite.nameplates.neutralSkinEnabled", "enable neutral nameplates")
Destination("msufsuite.damageMeter.headerTimer", "hide damage timer|hide damage meter timer|damage meter timer ausblenden")
for _, lane in ipairs({ "buff", "debuff" }) do
    local plural = lane .. "s"
    Destination("auras3.perUnit.player.layout." .. lane .. "GroupIconSize",
        "make " .. plural .. " bigger|" .. plural .. " bigger|" .. plural .. " größer|" .. plural .. " groesser|" .. plural .. " größer machen")
end

Destination("general.unitTooltipMode", "unit tooltip combat|hide unit tooltips in combat|hide tooltips in combat|" ..
    "turn off mouseover tooltip combat|disable tooltips in combat|mouseover tooltip combat|tooltips im kampf ausblenden|" ..
    "tooltip im kampf ausblenden|mauszeiger tooltip im kampf|tooltips nur ausserhalb des kampfes|" ..
    "tooltip in combat only with a key|tooltip only with ctrl in combat|show tooltips in combat|" ..
    "tooltip im kampf nur mit taste|tooltip im kampf nur mit strg|tooltips im kampf anzeigen")
Destination("general.showGCDBar", "where s the gcd sparkle|gcd sparkle|gcd flash|gcd indicator|gcd anzeige|global cooldown indicator")
Destination("general.powerColorMode", "power bar colors")
Destination("msufsuite.nameplates.enemyCastEnabled", "enemy cast visibility")
Destination("msufsuite.minimap.size", "minimap dimensions")
Destination("msufsuite.minimap.infoClock", "minimap clock visibility")
Destination("boss.bossLayoutMode", "boss frame layout mode")
Destination("msufsuite.cooldownManager.c1_name", "bar name")
Destination("general.castbarTexture", "castbar texture|cast bar texture|zauberleistentextur")
Destination("general.focusCastbarOverrideColor", "focus castbar color|fokus zauberleistenfarbe")
Destination("bars.barOutlineThickness", "frame border thickness|frame outline thickness|rahmendicke")
Destination("general.menuFontKey", "menu font|menu typeface|menueschrift|menueschriftart")
Destination("msufsuite.minimap.enabled", "minimap appearance")
Destination("msufsuite.cooldownManager.ess_pandemic", "pandemie|pandemiefenster|pandemic window|pandemic")
Destination("msufsuite.tooltipDetails.borderColor", "tooltip border color")
Destination("msufsuite.objectives.showRaid", "boss phases|raid phases|bossphasen|bigwigs|big wigs|deadly boss mods|dbm|bigwigs phases|dbm phases")
local requestUnits = { zielanzeige = "target", targets = "target", ziels = "target", spielers = "player", begleiters = "pet" }
local function RegisterFrameRequests()
    for _, unitSpec in ipairs({
        { "player", "player", "spieler" },
        { "target", "target", "ziel" },
        { "targettarget", "target of target", "ziel des ziels" },
        { "focus", "focus", "fokus" },
        { "focustarget", "focus target", "fokusziel" },
        { "pet", "pet", "begleiter" },
        { "pettarget", "pet target", "begleiterziel" },
        { "boss", "boss", "boss" },
        { "arena", "arena", "arena" },
    }) do
        local target = { settingKey = unitSpec[1] .. ".enabled" }
        local en, de = unitSpec[2], unitSpec[3]
        local scope = unitSpec[1]
        requestUnits[scope], requestUnits[de] = en, en
        requestUnits[en .. "frame"], requestUnits[de .. "rahmen"] = en, en
        local title = scope:sub(1, 1):upper() .. scope:sub(2)
        if scope == "player" or scope == "target" or scope == "focus" or scope == "boss" or scope == "arena" then
            local prefix = (scope == "boss" or scope == "arena") and (scope .. "Cast") or ("castbar" .. title)
            local icon = (scope == "boss" or scope == "arena") and ("show" .. title .. "CastIcon") or (prefix .. "ShowIcon")
            Destination("general." .. icon, en .. " cast icon")
            Destination("general." .. prefix .. "TimeFormat", en .. " cast time format")
            Data.CONTROL_QUERY_TARGETS[en .. " castbar width"] = { controlId = "menu2.uf_" .. scope .. ".unit.castbar.manual_width" }
            Destination("general.show" .. title .. "CastTime", en .. " cast time visibility")
        end
        Destination(scope .. ".showLevelIndicator", en .. " level visibility")
        Destination(scope .. ".portraitMode", en .. " portrait visibility")
        Destination(scope .. ".nameFontSize", en .. " name size")
        if scope == "player" or scope == "target" or scope == "focus" or scope == "boss" or scope == "arena" then
            local castbar = { controlId = "menu2.uf_" .. scope .. ".unit.castbar.enabled" }
            Data.CONTROL_QUERY_TARGETS[en .. " castbar visibility"] = castbar
            if scope == "player" then
                Data.CONTROL_QUERY_TARGETS.quartz, Data.CONTROL_QUERY_TARGETS.gnosis = castbar, castbar
            end
        end
        Destination(scope .. ".showPowerBar", en .. " mana bar visibility")
        Destination(scope .. ".healthColorMode", en .. " health bar class color")
        -- Pet Frame Color has its own color picker alongside the class-color switch.
        Destination(scope == "pet" and "general.petFrameColor" or scope .. ".healthBarColor", en .. " frame color")
        Destination(scope .. ".opacityEnabled", en .. " frame transparency")
        Data.CONTROL_QUERY_TARGETS[en .. " power below health"] = {
            settingKey = scope .. ".embedPowerBarIntoHealth", suggestOff = true,
        }
        HighlightTargets(scope, en .. " ", de .. " ")
        Destination(scope .. ".textCenter", "show " .. en .. " health percentage|" .. en .. " health percentage|" ..
            en .. " percentage|" .. de .. " leben in prozent|" .. de .. " prozent anzeigen")
        Destination(scope .. ".showHP", en .. " health numbers|" .. de .. " lebenspunkte anzeigen")
        if not scope:match(".target$") then
            local unit = (scope == "arena" or scope == "boss") and scope .. "1" or scope
            for _, lane in ipairs({ "buff", "debuff" }) do
                local path = "auras3.perUnit." .. unit
                Destination(path .. ".filters." .. lane .. "s.onlyMine", en .. " own " .. lane .. "s")
                Destination(path .. ".layout." .. lane .. "Anchor", en .. " anchor " .. lane .. "s")
                Destination(path .. ".layoutShared." .. lane .. "SortMethod", en .. " sort " .. lane .. "s")
                Destination(path .. ".layoutShared." .. lane .. "ShowCooldownText", en .. " " .. lane .. "s remaining time")
                local big, larger = lane .. "s bigger", lane .. "s größer"
                Destination("auras3.perUnit." .. unit .. ".layout." .. lane .. "GroupIconSize",
                    "make " .. en .. " " .. big .. "|" .. en .. " " .. big .. "|" .. de .. " " .. larger ..
                    "|" .. larger .. " " .. de .. "|" .. larger .. " machen " .. de)
            end
        end
        for _, phrase in ipairs({
            "turn off " .. en .. " frame", "disable " .. en .. " frame", "hide " .. en .. " frame",
            "enable " .. en .. " frame", "show " .. en .. " frame",
            de .. " frame ausblenden", de .. " frame ausschalten", de .. " frame deaktivieren",
            de .. " frame aktivieren", de .. " frame anzeigen",
        }) do
            Data.CONTROL_QUERY_TARGETS[phrase] = target
        end
    end

    for _, scope in ipairs({ "party", "raid" }) do
        local function GroupTarget(phrase, suffix, setting)
            Data.CONTROL_QUERY_TARGETS[scope .. " " .. phrase] = {
                pageKey = "gf_layout", controlSuffix = suffix, querySettingKey = "gf_" .. scope .. "." .. setting,
            }
        end
        GroupTarget("frame spacing", ".group.field.spacing", "spacing")
        GroupTarget("units per column", ".group.field.unitspercolumn", "unitsPerColumn")
        Data.CONTROL_QUERY_TARGETS[scope .. " shorten names"] = {
            pageKey = "opt_fonts", controlSuffix = ".name.shortening.enabled", editorScope = scope,
            prepareKind = "editorScope", prepareValue = scope, scopeSetting = "gf_" .. scope .. ".nameMaxChars",
        }
        GroupTarget("names visibility", ".group.field.showname", "showName")
        GroupTarget("health percentage", ".group.text.hp.slot.mode", "textCenter")
        Destination("gf_" .. scope .. ".roleIcon", scope .. " role visibility")
        GroupTarget("frame growth", ".group.field.growth", "growth")
        GroupTarget("horizontal growth", ".group.field.growth.option.right", "growth")
        GroupTarget("vertical growth", ".group.field.growth.option.down", "growth")
        for _, dimension in ipairs({ "width", "height" }) do
            Data.CONTROL_QUERY_TARGETS[scope .. " frame " .. dimension] = { pageKey = "gf_layout",
                controlSuffix = ".group.field." .. dimension, querySettingKey = "gf_" .. scope .. "." .. dimension }
        end
        for _, lane in ipairs({ "buff", "debuff" }) do
            local target = { pageKey = "gf_auras", controlSuffix = ".lane." .. lane .. ".layout.size",
                prepareKind = "groupAuraWorkspace", prepareValue = scope .. "_" .. lane .. "_layout" }
            local subject = scope .. " " .. lane
            for _, suffix in ipairs({ " size", "s size", " icon size", "s bigger", "s größer", "s groesser", " größe" }) do
                Data.CONTROL_QUERY_TARGETS[subject .. suffix] = target
            end
        end
    end
end
RegisterFrameRequests()

-- A shape request without time or numbers belongs to the shared icon picker.
local roundIcons = { settingKey = "auras3.shared.appearanceIconShapes.buff" }
for _, shape in ipairs({ "round", "rounded", "runde", "abgerundete" }) do
    for _, kind in ipairs({ "buffs", "debuffs", "auras" }) do
        Data.CONTROL_QUERY_TARGETS[shape .. " " .. kind] = roundIcons
    end
end
local targetCastTime = { settingKey = "general.castbarTargetTimePosition" }
Data.CONTROL_QUERY_TARGETS["target cast time"] = targetCastTime
Data.CONTROL_QUERY_TARGETS["ziel zauberzeit"] = targetCastTime

-- Native search subjects share the registered Core targets. Keep each language
-- packed until the search menu selects it; # marks the complete subject.
Data.CONTROL_QUERY_LANGUAGES = {
    enUS = {
        frames = "how do I set up #|where is the # option|how can I adjust #|how do I adjust #|I want to change #|" ..
            "I would like to change #|I\x27d like to change #|where can I adjust #|" ..
            "is there a setting for #|where are the settings for #|where can I configure #|what settings are there for #|" ..
            "how do I turn on #|how do I turn off #|can I enable #|can I disable #|where can I turn # on|where can I turn # off",
        sync = "profile sync|profile syncing",
        mana = "mana cost preview|spell cost preview",
        variants = "profile variants|profile variations",
    },
    deDE = {
        frames = "wo finde ich die Einstellung für #|wo ist die Option für #|wo kann ich # einstellen|wie stelle ich # ein|" ..
            "wo kann ich # ändern|wo ändere ich #|wie kann ich # ändern|ich möchte # ändern|ich will # ändern|wo stelle ich # ein|" ..
            "gibt es eine Einstellung für #|wo sind die Einstellungen für #|wie aktiviere ich #|wie deaktiviere ich #|" ..
            "wo schalte ich # ein|wo schalte ich # aus|wie kann ich # einschalten|wie kann ich # ausschalten",
        sync = "Profilsynchronisierung|Profilabgleich",
        mana = "Manakostenvorschau|Vorschau der Manakosten",
        variants = "Profilvarianten",
    },
    esES = {
        frames = "dónde encuentro #|dónde está la opción de #|dónde se configura #|dónde puedo ajustar #|cómo configuro #|cómo cambio #|" ..
            "dónde puedo encontrar #|quiero cambiar #|cómo puedo cambiar #|me gustaría cambiar #|cómo le cambio #|" ..
            "dónde están los ajustes de #|dónde está #|cómo activo #|cómo desactivo #|cómo puedo activar #|cómo puedo desactivar #",
        articles = "el|la|los|las",
        sync = "sincronización de perfiles|sincronización del perfil",
        mana = "vista previa del coste de maná|vista previa del costo de maná|previsualización de maná",
        variants = "variantes de perfil|variantes del perfil",
    },
    frFR = {
        frames = "où se trouve #|où trouver #|où puis-je régler #|où sont les réglages pour #|comment configurer #|comment modifier #|où est #|" ..
            "où puis-je trouver #|je voudrais modifier #|je veux changer #|comment changer #|" ..
            "où sont les paramètres de #|comment activer #|comment désactiver #|comment puis-je changer #",
        articles = "le|la|les|l",
        sync = "synchronisation des profils|synchro des profils",
        mana = "prévisualisation du coût en mana|aperçu du coût en mana",
        variants = "variantes de profil|variantes du profil",
    },
    itIT = {
        frames = "dove trovo #|dove si trova #|dove trovo la voce #|dove posso modificare #|come imposto #|come configuro #|dove posso trovare #|" ..
            "vorrei modificare #|come posso cambiare #|voglio cambiare #|come cambio #|" ..
            "dove sono le impostazioni di #|come attivo #|come disattivo #|come posso attivare #|come posso disattivare #",
        articles = "il|lo|la|i|gli|le|l",
        sync = "sincronizzazione dei profili|sincronizzazione profili",
        mana = "anteprima del costo in mana|previsione del costo in mana",
        variants = "varianti del profilo|varianti dei profili",
    },
    ptBR = {
        frames = "onde encontro #|onde fica #|onde fica a opção de #|onde posso ajustar #|como configuro #|como altero #|onde posso encontrar #|" ..
            "quero mudar #|como faço para mudar #|como posso alterar #|" ..
            "onde estão as configurações de #|como ativar #|como desativar #|como posso ativar #|como posso desativar #",
        articles = "o|a|os|as",
        sync = "sincronização de perfis|sincronização de perfil",
        mana = "prévia do custo de mana|pré-visualização do custo de mana",
        variants = "variantes de perfil|variações de perfil",
    },
    ruRU = {
        frames = "где найти #|где в настройках #|где включить #|как настроить #|как изменить #|" ..
            "где находится #|как мне изменить #|хочу изменить #|как поменять #|" ..
            "где настройки #|как включить #|как отключить #|где отключить #|как мне настроить #",
        sync = "синхронизацию профилей|синхронизация профилей",
        mana = "предпросмотр затрат маны|предпросмотр стоимости маны",
        variants = "варианты профиля|варианты профилей",
    },
    koKR = {
        frames = "# 설정은 어디에 있나요|# 설정이 어디 있나요|#은 어디서 설정하나요|#는 어디서 설정하나요|" ..
            "어디서 #을 설정하나요|어디서 #를 설정하나요|# 설정은 어디 있나요|# 설정 어디서 해요|" ..
            "# 바꾸고 싶어요|#을 바꾸고 싶어요|#를 바꾸고 싶어요|# 어떻게 바꾸나요|" ..
            "# 어디에 있나요|# 설정은 어디인가요|# 어떻게 켜나요|# 어떻게 끄나요|# 켜는 방법|# 끄는 방법",
        sync = "프로필 동기화|프로필 연동",
        mana = "마나 소모량 미리보기|마나 비용 미리보기",
        variants = "프로필 변형|프로필 변형판",
    },
    zhCN = {
        frames = "#在哪里设置|#在哪里|#设置在哪|哪里可以设置#|怎么设置#|如何更改#|在哪里可以设置#|我在哪里设置#|我想调整#|我想更改#|怎么调整#|怎么修改#|怎么更改#|" ..
            "怎么开启#|如何开启#|怎么关闭#|如何关闭#|在哪里打开#|在哪设置#|#怎么设置|#怎么关|#怎么开",
        sync = "配置同步|配置文件同步",
        mana = "法力消耗预览|蓝耗预览",
        variants = "配置变体|配置文件变体",
    },
    zhTW = {
        frames = "#在哪裡設定|#在哪裡|#設定在哪|哪裡可以設定#|怎麼設定#|如何變更#|在哪裡可以設定#|我要去哪裡設定#|我想調整#|我想更改#|怎麼調整#|怎麼修改#|怎麼更改#|" ..
            "怎麼開啟#|如何開啟#|怎麼關閉#|如何關閉#|在哪裡開啟#|在哪設定#|#怎麼設定|#怎麼關|#怎麼開",
        sync = "設定檔同步|同步設定檔",
        mana = "法力消耗預覽|耗魔預覽",
        variants = "設定檔變體|設定檔變化版",
    },
}
Data.CONTROL_QUERY_LANGUAGES.enGB = Data.CONTROL_QUERY_LANGUAGES.enUS
Data.CONTROL_QUERY_LANGUAGES.esMX = Data.CONTROL_QUERY_LANGUAGES.esES

-- Compact native wording for common feature searches. Search routing still resolves only indexed controls/pages.
AddAliasTerms("zielframe", "target frame|target size|target scale")
AddAliasTerms("zielrahmen", "target frame|target size|target scale")
AddAliasTerms("targetframe", "target frame|target size|target scale")
AddAliasTerms("targetframesize", "target frame|target size|target scale")
AddAliasTerms("castbarfarbe", "castbar|cast bar color|castbar color")
AddAliasTerms("partyframeshidden", "party frames|group frames|layout|hidden|visibility")
AddAliasTerms("taschen", "bags|backpack|inventory")
AddAliasTerms("sacs", "bags|backpack|inventory")
AddAliasTerms("bolsas", "bags|backpack|inventory")
AddAliasTerms("가방", "bags|backpack|inventory")
AddAliasTerms("背包", "bags|backpack|inventory")
AddAliasTerms("сумки", "bags|backpack|inventory")
AddAliasTerms("minikarte", "minimap|minimap icon|miscellaneous")
AddAliasTerms("minicarte", "minimap|minimap icon|miscellaneous")
AddAliasTerms("мини карта", "minimap|minimap icon|miscellaneous")
AddAliasTerms("小地图", "minimap|minimap icon|miscellaneous")
AddAliasTerms("小地圖", "minimap|minimap icon|miscellaneous")
AddAliasTerms("cooldowns", "cooldown|cooldown manager|cooldown timers")
AddAliasTerms("재사용 대기시간", "cooldown|cooldown manager|cooldown timers")
AddAliasTerms("冷却", "cooldown|cooldown manager|cooldown timers")
AddAliasTerms("冷卻", "cooldown|cooldown manager|cooldown timers")

-- Spanish (Spain) and Spanish (Mexico) share one row set; each gets its own table.
local function SpanishSearchExamples()
    return {
        {"Tamaño del objetivo", "tamaño marco objetivo", "uf_target"},
        {"Color de la barra de lanzamiento", "color barra lanzamiento", "opt_castbar"},
        {"Marcos de grupo ocultos", "marcos de grupo ocultos", "gf_layout"},
        {"Bolsas", "bolsas", "suite_bags"},
        {"Minimapa", "minimapa", nil},
        {"Reutilizaciones", "tiempos de reutilización", "suite_cooldownManager"},
    }
end
Data.SEARCH_EXAMPLES = {
    enUS = {
        {"Target size", "target size", "uf_target"},
        {"Cast bar color", "castbar color", "opt_castbar"},
        {"Hidden party frames", "party frames hidden", "gf_layout"},
        {"Bags", "bags", "suite_bags"},
        {"Minimap", "minimap icon"},
        {"Cooldowns", "cooldown timers", "suite_cooldownManager"},
    },
    enGB = {
        {"Target size", "target size", "uf_target"},
        {"Cast bar colour", "castbar colour", "opt_castbar"},
        {"Hidden party frames", "party frames hidden", "gf_layout"},
        {"Bags", "bags", "suite_bags"},
        {"Minimap", "minimap icon"},
        {"Cooldowns", "cooldown timers", "suite_cooldownManager"},
    },
    deDE = {
        {"Zielframe Größe", "zielframe groesser", "uf_target"},
        {"Zauberleistenfarbe", "castbar farbe", "opt_castbar"},
        {"Versteckte Gruppenrahmen", "gruppenrahmen verborgen", "gf_layout"},
        {"Taschen", "taschen", "suite_bags"},
        {"Minikarte", "minikarte", nil},
        {"Abklingzeiten", "abklingzeiten", "suite_cooldownManager"},
    },
    esES = SpanishSearchExamples(),
    esMX = SpanishSearchExamples(),
    frFR = {
        {"Taille de la cible", "taille cadre cible", "uf_target"},
        {"Couleur de barre d'incantation", "couleur barre incantation", "opt_castbar"},
        {"Cadres de groupe cachés", "cadres groupe cachés", "gf_layout"},
        {"Sacs", "sacs", "suite_bags"},
        {"Mini-carte", "minicarte", nil},
        {"Temps de recharge", "temps de recharge", "suite_cooldownManager"},
    },
    itIT = {
        {"Dimensione del bersaglio", "dimensione riquadro bersaglio", "uf_target"},
        {"Colore barra di lancio", "colore barra lancio", "opt_castbar"},
        {"Riquadri gruppo nascosti", "riquadri gruppo nascosti", "gf_layout"},
        {"Borse", "borse", "suite_bags"},
        {"Minimappa", "minimappa", nil},
        {"Tempi di recupero", "tempi di recupero", "suite_cooldownManager"},
    },
    ptBR = {
        {"Tamanho do alvo", "tamanho quadro alvo", "uf_target"},
        {"Cor da barra de lançamento", "cor barra lancamento", "opt_castbar"},
        {"Quadros de grupo ocultos", "quadros grupo ocultos", "gf_layout"},
        {"Bolsas", "bolsas", "suite_bags"},
        {"Minimapa", "minimapa", nil},
        {"Recargas", "recarga", "suite_cooldownManager"},
    },
    ruRU = {
        {"Размер цели", "размер рамки цели", "uf_target"},
        {"Цвет полосы заклинания", "цвет полосы заклинания", "opt_castbar"},
        {"Скрытые групповые рамки", "скрытые рамки группы", "gf_layout"},
        {"Сумки", "сумки", "suite_bags"},
        {"Миникарта", "мини карта", nil},
        {"Перезарядка", "перезарядка", "suite_cooldownManager"},
    },
    koKR = {
        {"대상 프레임 크기", "대상 프레임 크기", "uf_target"},
        {"시전 바 색상", "시전 바 색상", "opt_castbar"},
        {"숨겨진 파티 프레임", "숨겨진 파티 프레임", "gf_layout"},
        {"가방", "가방", "suite_bags"},
        {"미니맵", "미니맵", nil},
        {"재사용 대기시간", "재사용 대기시간", "suite_cooldownManager"},
    },
    zhCN = {
        {"目标框体大小", "目标大小", "uf_target"},
        {"施法条颜色", "施法条颜色", "opt_castbar"},
        {"隐藏的小队框体", "隐藏小队框体", "gf_layout"},
        {"背包", "背包", "suite_bags"},
        {"小地图", "小地图", nil},
        {"冷却", "冷却", "suite_cooldownManager"},
    },
    zhTW = {
        {"目標框架大小", "目標大小", "uf_target"},
        {"施法條顏色", "施法條顏色", "opt_castbar"},
        {"隱藏的小隊框架", "隱藏小隊框架", "gf_layout"},
        {"背包", "背包", "suite_bags"},
        {"小地圖", "小地圖", nil},
        {"冷卻", "冷卻", "suite_cooldownManager"},
    },
}

-- These examples explicitly advertise the Suite's cooldown manager. Keep that
-- owner ahead of generic aura cooldown controls after native synonym expansion.
-- Exact targets only rank records that the installed provider actually exposes.
for _, examples in pairs(Data.SEARCH_EXAMPLES) do
    for _, example in ipairs(examples) do
        if example[3] == "suite_cooldownManager" then
            Data.CONTROL_QUERY_TARGETS[example[2]] = { pageKey = example[3] }
        end
    end
end

-- Common localized query components used by the example phrases above.
-- A color word adds color terms only: a bare "castbar" there matched every castbar row.
AddAliasTerms("groesser", "size|font size|width|height|scale")
AddAliasTerms("größer", "size|font size|width|height|scale")
AddAliasTerms("farbe", "color|castbar color")
AddAliasTerms("gruppenrahmen", "party frames|group frames|layout")
AddAliasTerms("verborgen", "hidden|party frames|group frames")
AddAliasTerms("tamaño", "size|width|height|scale")
AddAliasTerms("marco", "frame|frames|party frames")
AddAliasTerms("objetivo", "target|target frame|target size")
AddAliasTerms("color", "color|castbar color")
AddAliasTerms("ocultos", "hidden|party frames|group frames")
AddAliasTerms("ocultosgrupo", "hidden|party frames|group frames")
AddAliasTerms("grupo", "group|party frames|group frames")
AddAliasTerms("taille", "size|width|height|scale")
AddAliasTerms("cadre", "frame|frames|party frames")
AddAliasTerms("cible", "target|target frame|target size")
AddAliasTerms("couleur", "color|castbar color")
AddAliasTerms("cachés", "hidden|party frames|group frames")
AddAliasTerms("dimensione", "size|width|height|scale")
AddAliasTerms("riquadro", "frame|frames|party frames")
AddAliasTerms("bersaglio", "target|target frame|target size")
AddAliasTerms("colore", "color|castbar color")
AddAliasTerms("nascosti", "hidden|party frames|group frames")
AddAliasTerms("gruppo", "group|party frames|group frames")
AddAliasTerms("tamanho", "size|width|height|scale")
AddAliasTerms("quadro", "frame|frames|party frames")
AddAliasTerms("alvo", "target|target frame|target size")
AddAliasTerms("cor", "color|castbar color")
AddAliasTerms("размер", "size|width|height|scale")
AddAliasTerms("рамки", "frame|frames|party frames")
AddAliasTerms("цели", "target|target frame|target size|цель")
AddAliasTerms("цвет", "color|castbar color")
AddAliasTerms("полосы", "castbar|cast bar|castbar color")
AddAliasTerms("скрытые", "hidden|party frames|group frames")
AddAliasTerms("группы", "group|party frames|group frames")
AddAliasTerms("대상", "target|target frame|target size")
AddAliasTerms("프레임", "frame|frames|party frames")
AddAliasTerms("크기", "size|width|height|scale")
AddAliasTerms("시전", "castbar|cast bar|castbar color")
AddAliasTerms("바", "castbar|cast bar|castbar color")
AddAliasTerms("색상", "color|castbar color")
AddAliasTerms("숨겨진", "hidden|party frames|group frames")
AddAliasTerms("파티", "party|party frames|group frames")
AddAliasTerms("目标框体大小", "target frame|target size|scale")
AddAliasTerms("施法条颜色", "castbar|castbar color|color")
AddAliasTerms("隐藏小队框体", "hidden|party frames|group frames")
AddAliasTerms("目標框架大小", "target frame|target size|scale")
AddAliasTerms("施法條顏色", "castbar|castbar color|color")
AddAliasTerms("隱藏小隊框架", "hidden|party frames|group frames")

-- CJK query segments used by the compact locale examples.
AddAliasTerms("目标", "target|target frame")
AddAliasTerms("框体", "frame|unit frame")
AddAliasTerms("大小", "width|height|scale|size")
AddAliasTerms("施法条", "castbar|cast bar")
AddAliasTerms("颜色", "color|castbar color")
AddAliasTerms("隐藏", "hidden|hide|party frames")
AddAliasTerms("小队", "party|party frames|group frames")
AddAliasTerms("目標", "target|target frame")
AddAliasTerms("框架", "frame|unit frame")
AddAliasTerms("顏色", "color|castbar color")
AddAliasTerms("隱藏", "hidden|hide|party frames")
AddAliasTerms("隊伍", "party|party frames|group frames")


AddAliasTerms("施法条颜色", "castbar|cast bar|interrupt")
AddAliasTerms("施法條顏色", "castbar|cast bar|interrupt")


-- Natural sentence grammar and compact domain nouns for localized questions.
local localizedHardStops = [[
al estan mis sono dove sont mes le la les du des ma mia mie miei onde estao minhas meus где мои 를 을 은 는 이 가 에서 에 어디에 있나요 설정은 设置在哪里 設定在哪裡 在哪里 在哪裡 我想
]]
for word in localizedHardStops:gmatch("%S+") do Data.STOP_WORDS[word] = true end
local localizedSoftStops = [[ quiero cambiar je veux changer voglio cambiare quero mudar хочу изменить 변경하고 싶어요 ]]
for word in localizedSoftStops:gmatch("%S+") do Data.QUERY_SOFT_STOP_WORDS[word] = true end
local AddLocalizedAlias = AddAliasTerms
AddLocalizedAlias("borse", "bags|backpack|inventory")
AddLocalizedAlias("camelot", "round level badge|medallion")
AddLocalizedAlias("medallion", "round level badge")
AddLocalizedAlias("borde", "border|edge")
AddLocalizedAlias("borda", "border|edge")
AddLocalizedAlias("bordersize", "border size|border width|border thickness")
AddLocalizedAlias("randstaerke", "border size|border thickness|randdicke|rahmendicke")
AddLocalizedAlias("borsa", "bags|backpack|inventory")
AddLocalizedAlias("bolsa", "bags|backpack|inventory")
AddLocalizedAlias("bolsas", "bags|backpack|inventory")
AddLocalizedAlias("sac", "bags|backpack|inventory")
AddLocalizedAlias("sacs", "bags|backpack|inventory")
AddLocalizedAlias("taschen", "bags|backpack|inventory")
AddLocalizedAlias("сумки", "bags|backpack|inventory")
AddLocalizedAlias("가방", "bags|backpack|inventory")
AddLocalizedAlias("背包", "bags|backpack|inventory")
AddLocalizedAlias("recarga", "cooldown|cooldown manager|cooldown timers")
AddLocalizedAlias("recargas", "cooldown|cooldown manager|cooldown timers")
AddLocalizedAlias("перезарядка", "cooldown manager|cooldown timers|менеджер восстановления|времени восстановления")


-- Additional inflected sentence fillers, kept separate from feature vocabulary.
for word in ([[ ich den will meinen meinem meiner vom too am put side by ]]):gmatch("%S+") do Data.STOP_WORDS[word] = true end
for word in ([[ möchte moechte machen mache aendere sehe sehen ]]):gmatch("%S+") do Data.QUERY_SOFT_STOP_WORDS[word] = true end
-- Everyday names describe the setting, without assigning a unit or changing it.
AddAliasTerms("lebenszahl", "health text|health|text|font size")
AddAliasTerms("lebenszahlen", "health text|health|text|font size")
AddAliasTerms("numbers", "text|health text|font size")
AddAliasTerms("zahl", "text|font size")
AddAliasTerms("zahlen", "text|font size")
AddAliasTerms("spielerbalken", "player frame|playerframe")
AddAliasTerms("zielbalken", "target frame|targetframe")
AddAliasTerms("klein", "size|scale|width|height|font size")
AddAliasTerms("kleiner", "size|scale|width|height|font size")
AddAliasTerms("durchsichtig", "opacity|alpha|transparency")
AddAliasTerms("durchsichtigkeit", "opacity|alpha|transparency")
AddAliasTerms("gruppenmitglieder", "party|group frames|party frames")
AddAliasTerms("members", "party|group frames|party frames")
AddAliasTerms("nebeneinander", "horizontal|growth|group layout")
AddAliasTerms("rueckgaengig", "undo|redo")

local HUMAN_REQUEST_WORDS = "i|my|want|how|where|why|make|too|put|hide|show|numbers|lebenszahl|lebenszahlen|"
    .. "ich|mein|meine|meinen|meinem|wie|wo|warum|machen|moechte|will|zu|ausblenden|anzeigen"
local HUMAN_DETAIL_WORDS = "buff|buffs|debuff|debuffs|aura|auras|portrait|portraits|portraet|castbar|cast bar|cast bars|zauberleiste|"
    .. "indicator|indicators|symbol|symbols|icon|icons|background|hintergrund"
local HUMAN_OTHER_CONTEXT_WORDS = "chat|minimap|minikarte|nameplate|nameplates|name plate|namensplaketten|bags|bag|taschen|"
    .. "damage meter|dps meter|schadensmesser|action bar|action bars|aktionsleisten|cooldown|cooldowns|cdm|abklingzeiten|"
    .. "quest|quests|tooltip|cursor|data texts|datatexts|rune|runes|combo|essence|klassenressourcen|ping|pings|pingen|pinge|pingsystem"
local HUMAN_QUALIFIER_WORDS = "only|except|when|while|during|mine|not mine|filter|filters|friendly|enemy|combat|"
    .. "nur|ausser|ausgenommen|wenn|waehrend|meine buffs|meine debuffs|eigene|fremde|kampf|freundlich|feindlich"
local HUMAN_RESOURCE_WORDS = "power|mana|resource|resources|ressource|ressourcen|energy|energie|rage|wut|focus power|fokusenergie"

-- Finite native vocabulary shared by ordinary search and conversational intent.
-- esMX shares Spanish vocabulary; enGB shares English. Locale packs still own labels.
local NATIVE_QUERY_WORDS = {
    { -- enUS
        roundDirection = "round up|round down|roundup|rounddown|rounded up|rounded down|rounding up|rounding down|rounds up|rounds down",
        roundVerb = "round|rounding|rounded|rounds|ceil|floor|ceiling",
        roundTime = "time|times|seconds|second|timer|timers|duration|countdown|countdowns|digits",
        roundOther = "corner|corners|cdm|cooldown manager|cast bar|health points|percent|percentage|radius",
        roundShape = "shape|shapes|border|borders|edges|texture|textures|portrait|portraits|badges|bars",
        size = "larger|smaller|enlarge|shrink",
        name = "name|names",
        grammar = "do|does|can|could|please",
        targettarget = "target s target|target of my target",
        focustarget = "focus s target|target of my focus",
        pettarget = "pet s target|target of my pet",
        auraDetail = "timer|timers|border|borders|swipe|glow|stack|stacks|duration",
        tab = "tab|tabs",
        suiteDetail = "button|buttons|drawer|artwork|shadow|shadows|tooltip|color|colour",
    },
    { -- deDE
        roundDirection = "aufrunden|aufgerundet|aufrundet|aufrundung|aufzurunden",
        roundDown = "abrunden|abgerundet|abrundet|abrundung|abzurunden",
        roundVerb = "runden|runde|rundet|rundung|gerundet",
        roundTime = "sekunden|sekunde|restzeit|restdauer|zeit|laufzeit|dauer|abklingzeit|zahlen|zahl|ziffern",
        roundOther = "ecke|ecken|rahmenecken|eckradius|lebenspunkte|prozent",
        roundShape = "rahmen|umrandung|rand|ränder|form|balken|fenster|symbol|symbole|textur|texturen",
        player = "spielerrahmen|spielerrahmens",
        target = "zielrahmen|zielrahmens|ziels",
        focus = "fokus",
        size = "vergrößern|verkleinern|größere|kleinere",
        request = "möchte|möchten|machen|warum|wo|wie",
        grammar = "meines|meiner|möchte|möchten",
        name = "namen|namens",
        health = "lebensbalken|lebenszahlen",
        numbers = "lebenszahlen|zahlen",
        chat = "chat|chatfenster",
        bags = "taschen|rucksack",
        minimap = "minikarte",
        targettarget = "ziel meines ziels|ziel des zieles",
        focustarget = "ziel meines fokus",
        pettarget = "ziel meines begleiters",
        qualifier = "freundlich|freundliche|feindlich|feindliche|gegnerisch|gegnerische",
        auraDetail = "timer|rand|raender|leuchten|stapel|dauer|filter",
        tab = "tab|tabs|reiter",
        suiteDetail = "knopf|knoepfe|schaltflaeche|schaltflaechen|schublade|grafik|schatten|tooltip|farbe",
    },
    { -- esES
        roundDirection = "redondear hacia arriba|redondear hacia abajo|redondeo hacia arriba|redondeo hacia abajo|redondear al alza|redondear a la baja",
        roundVerb = "redondear|redondeo|redondea|redondean|redondeado|redondeados|redondeada|redondeadas",
        roundTime = "tiempo|duración|segundos|temporizador|temporizadores|cuenta atrás|número|números|cifras",
        roundOther = "esquinas|esquina",
        request = "quiero|cómo|dónde|por qué|ocultar|mostrar|muy",
        grammar = "quiero|puedo|hacer|sean|mi|mis|que|los|las|del|en",
        player = "jugador|jugadora",
        target = "objetivo",
        focus = "foco",
        pet = "mascota",
        boss = "jefe|jefes",
        arena = "arena",
        targettarget = "objetivo del objetivo|objetivo de mi objetivo",
        focustarget = "objetivo del foco|objetivo de mi foco",
        pettarget = "objetivo de la mascota|objetivo de mi mascota",
        group = "grupo|banda|miembros del grupo",
        size = "tamaño|agrandar|aumentar|grande|grandes|pequeño|pequeños",
        text = "texto|fuente|letra|letras",
        numbers = "números|número",
        health = "vida|salud|barra de salud|barra de vida",
        name = "nombre|nombres",
        move = "mover|desplazar",
        missing = "no veo|no aparece|invisible|desaparecido",
        opacity = "transparente|transparencia|opacidad",
        buff = "beneficio|beneficios",
        debuff = "perjuicio|perjuicios",
        hide = "ocultar|esconder",
        show = "mostrar",
        horizontal = "uno al lado del otro|horizontal",
        vertical = "vertical|uno debajo del otro",
        qualifier = "solo|sólo|solamente|excepto|cuando|combate|mis beneficios|mis perjuicios|propios|amigo|amigos|" ..
            "amistoso|amistosos|enemigo|enemigos|enemiga|enemigas",
        resource = "maná|poder|energía|ira|recurso|recursos",
        icon = "icono|iconos|indicador|indicadores",
        castbar = "barra de lanzamiento|barra de hechizos",
        portrait = "retrato",
        background = "fondo",
        chat = "chat",
        minimap = "minimapa|minimapa cuadrado",
        bags = "bolsas|bolsa|mochila|inventario",
        nameplates = "placas de nombre|placas de nombres",
        meter = "medidor de daño|medidor de sanación",
        actionbars = "barras de acción|barra de acción",
        cooldowns = "tiempos de reutilización|tiempo de reutilización",
        quests = "misiones|rastreador de misiones",
        classresources = "recursos de clase",
        auraDetail = "temporizador|temporizadores|borde|bordes|brillo|acumulaciones|duración|filtro|filtros",
        tab = "pestaña|pestañas",
        suiteDetail = "botón|botones|cajón|arte|sombra|sombras|descripción|color",
    },
    { -- frFR
        roundDirection = "arrondir au supérieur|arrondir à l’inférieur|arrondir vers le haut|arrondir vers le bas|arrondi supérieur|arrondi inférieur",
        roundVerb = "arrondir|arrondi|arrondis|arrondit|arrondies|arrondie|arrondissent",
        roundTime = "durée|temps|secondes|compte à rebours|chiffres|nombres|nombre",
        roundOther = "coins|angles",
        request = "je|veux|comment|où|pourquoi|masquer|afficher|trop",
        grammar = "je|veux|puis|peux|rendre|mettre|ma|mes|mon|le|la|les|du|de|des",
        player = "joueur|joueuse",
        target = "cible",
        focus = "focus|focalisation",
        pet = "familier",
        boss = "boss",
        arena = "arène",
        targettarget = "cible de la cible|cible de ma cible",
        focustarget = "cible du focus|cible de mon focus",
        pettarget = "cible du familier|cible de mon familier",
        group = "groupe|raid|membres du groupe",
        size = "taille|agrandir|augmenter|réduire|grand|grande|petit|petite",
        text = "texte|police|lettres",
        numbers = "chiffres|nombres",
        health = "vie|santé|barre de vie|barre de santé",
        name = "nom|noms",
        move = "déplacer|bouger",
        missing = "ne vois pas|ne voit pas|invisible|disparu|disparue",
        opacity = "transparent|transparente|transparence|opacité",
        buff = "amélioration|améliorations",
        debuff = "affaiblissement|affaiblissements",
        hide = "masquer|cacher",
        show = "afficher|montrer",
        horizontal = "côte à côte|horizontal|horizontalement",
        vertical = "vertical|verticalement",
        qualifier = "uniquement|seulement|sauf|quand|pendant|combat|mes améliorations|mes affaiblissements|ami|amis|amical|" ..
            "amicale|ennemi|ennemis|ennemie|ennemies",
        resource = "mana|puissance|énergie|rage|ressource|ressources",
        icon = "icône|icônes|indicateur|indicateurs",
        castbar = "barre d'incantation|barre de lancement",
        portrait = "portrait",
        background = "arrière-plan|fond",
        chat = "chat|discussion",
        minimap = "minicarte|mini-carte",
        bags = "sacs|sac|sac à dos|inventaire",
        nameplates = "barres de nom|plaques de nom",
        meter = "compteur de dégâts|compteur de soins",
        actionbars = "barres d'action|barre d'action",
        cooldowns = "temps de recharge|recharges",
        quests = "quêtes|suivi des quêtes",
        classresources = "ressources de classe",
        auraDetail = "minuteur|minuteurs|bordure|bordures|lueur|charges|durée|filtre|filtres",
        tab = "onglet|onglets",
        suiteDetail = "bouton|boutons|tiroir|illustration|ombre|ombres|infobulle|couleur",
    },
    { -- itIT
        roundDirection = "arrotondare per eccesso|arrotondare per difetto|arrotondamento per eccesso|arrotondamento per difetto",
        roundVerb = "arrotonda|arrotondare|arrotondo|arrotondamento|arrotondato|arrotondati|arrotondata|arrotondate|arrotondano",
        roundTime = "durata|tempo|secondi|cifre|numeri|numero",
        roundOther = "angoli",
        request = "voglio|come|dove|perché|nascondere|mostrare|troppo",
        grammar = "voglio|posso|rendere|mettere|mio|mia|il|lo|gli|i|le|del|della|di|sul",
        player = "giocatore|giocatrice",
        target = "bersaglio",
        focus = "focus|focalizzazione",
        pet = "famiglio|mascotte",
        boss = "boss",
        arena = "arena",
        targettarget = "bersaglio del bersaglio|bersaglio del mio bersaglio",
        focustarget = "bersaglio del focus|bersaglio del mio focus",
        pettarget = "bersaglio del famiglio|bersaglio del mio famiglio",
        group = "gruppo|incursione|membri del gruppo",
        size = "dimensione|dimensioni|ingrandire|aumentare|ridurre|grande|piccolo|piccola",
        text = "testo|carattere|caratteri",
        numbers = "numeri|numero",
        health = "salute|vita|barra della salute",
        name = "nome|nomi",
        move = "spostare|muovere",
        missing = "non vedo|non appare|invisibile|scomparso",
        opacity = "trasparente|trasparenza|opacità",
        buff = "beneficio|benefici",
        debuff = "penalità|effetti negativi",
        hide = "nascondere|nascondi",
        show = "mostrare|mostra",
        horizontal = "uno accanto all'altro|orizzontale|orizzontalmente",
        vertical = "verticale|verticalmente",
        qualifier = "solo|soltanto|tranne|quando|durante|combattimento|miei benefici|miei effetti|amico|amici|amichevole|" ..
            "amichevoli|nemico|nemici|nemica|nemiche",
        resource = "mana|potenza|energia|rabbia|risorsa|risorse",
        icon = "icona|icone|indicatore|indicatori",
        castbar = "barra di lancio|barra degli incantesimi",
        portrait = "ritratto",
        background = "sfondo",
        chat = "chat",
        minimap = "minimappa",
        bags = "borse|borsa|zaino|inventario",
        nameplates = "barre dei nomi|targhette",
        meter = "misuratore dei danni|misuratore delle cure",
        actionbars = "barre delle azioni|barra delle azioni",
        cooldowns = "tempi di recupero|tempo di recupero",
        quests = "missioni|tracciatore delle missioni",
        classresources = "risorse di classe",
        auraDetail = "timer|bordo|bordi|bagliore|cariche|durata|filtro|filtri",
        tab = "scheda|schede",
        suiteDetail = "pulsante|pulsanti|cassetto|grafica|ombra|ombre|suggerimento|colore",
    },
    { -- ptBR
        roundDirection = "arredondar para cima|arredondar para baixo|arredondamento para cima|arredondamento para baixo",
        roundVerb = "arredondar|arredondamento|arredonda|arredondados|arredondado|arredondada|arredondadas|arredondam",
        roundTime = "duração|tempo|segundos|contagem|temporizador|temporizadores|números|número|dígitos",
        roundOther = "cantos|bordas",
        request = "quero|como|onde|por que|ocultar|mostrar|muito",
        grammar = "quero|posso|deixar|colocar|meu|minha|meus|minhas|o|a|os|as|do|da|de|no",
        player = "jogador|jogadora",
        target = "alvo",
        focus = "foco",
        pet = "ajudante|mascote",
        boss = "chefe|chefes",
        arena = "arena",
        targettarget = "alvo do alvo|alvo do meu alvo",
        focustarget = "alvo do foco|alvo do meu foco",
        pettarget = "alvo do ajudante|alvo do meu ajudante",
        group = "grupo|raide|membros do grupo",
        size = "tamanho|aumentar|diminuir|ampliar|grande|pequeno|pequena",
        text = "texto|fonte|letras",
        numbers = "números|número",
        health = "vida|saúde|barra de vida",
        name = "nome|nomes",
        move = "mover|deslocar",
        missing = "não vejo|não aparece|invisível|desaparecido",
        opacity = "transparente|transparência|opacidade",
        buff = "benefício|benefícios|bônus",
        debuff = "penalidade|penalidades",
        hide = "ocultar|esconder",
        show = "mostrar|exibir",
        horizontal = "lado a lado|horizontal|horizontalmente",
        vertical = "vertical|verticalmente",
        qualifier = "apenas|somente|exceto|quando|durante|combate|meus benefícios|meus bônus|amigo|amigos|amigável|" ..
            "amigáveis|inimigo|inimigos|inimiga|inimigas",
        resource = "mana|poder|energia|raiva|recurso|recursos",
        icon = "ícone|ícones|indicador|indicadores",
        castbar = "barra de lançamento|barra de feitiços",
        portrait = "retrato",
        background = "fundo",
        chat = "chat|bate-papo",
        minimap = "minimapa",
        bags = "bolsas|bolsa|mochila|inventário",
        nameplates = "placas de nome|placas de identificação",
        meter = "medidor de dano|medidor de cura",
        actionbars = "barras de ação|barra de ação",
        cooldowns = "recargas|tempo de recarga",
        quests = "missões|rastreador de missões",
        classresources = "recursos de classe",
        auraDetail = "temporizador|temporizadores|borda|bordas|brilho|cargas|duração|filtro|filtros",
        tab = "aba|abas",
        suiteDetail = "botão|botões|gaveta|arte|sombra|sombras|dica|cor",
    },
    { -- ruRU
        roundDirection = "округлять вверх|округлять вниз|округление вверх|округление вниз|округлить вверх|округлить вниз",
        roundVerb = "округлять|округлить|округление|округляются|округляет|округляется",
        roundTime = "время|времени|длительность|длительности|секунды|секунд|числа|чисел|цифры|цифр|таймер|таймеры|таймеров",
        roundOther = "углы|углов",
        request = "хочу|как|где|почему|скрыть|показать|слишком",
        grammar = "хочу|можно|сделать|я|мой|мои|моего|мне|на|не|это",
        player = "игрок|игрока",
        target = "цель|цели|целью",
        focus = "фокус|фокуса",
        pet = "питомец|питомца|питомцу",
        boss = "босс|босса|боссы",
        arena = "арена|арены",
        targettarget = "цель цели|цели цели|цель моей цели",
        focustarget = "цель фокуса|цели фокуса|цель моего фокуса",
        pettarget = "цель питомца|цели питомца|цель моего питомца",
        group = "группа|группы|рейд|рейда|участников группы",
        size = "размер|увеличить|уменьшить|больше|меньше|маленький|маленькие",
        text = "текст|шрифт|шрифта|буквы",
        numbers = "цифры|числа",
        health = "здоровье|здоровья|полоса здоровья|полосу здоровья",
        name = "имя|имени",
        move = "переместить|передвинуть|сдвинуть",
        missing = "не вижу|не видно|пропал|пропала|исчез|исчезла",
        opacity = "прозрачный|прозрачной|прозрачность|прозрачным",
        buff = "бафф|баффы|усиления",
        debuff = "дебафф|дебаффы|ослабления",
        hide = "скрыть|спрятать",
        show = "показать|показывать",
        horizontal = "рядом|горизонтально|горизонтальный",
        vertical = "вертикально|вертикальный|друг под другом",
        qualifier = "только|кроме|когда|во время|бою|мои баффы|мои дебаффы|свои|дружественные|дружественных|вражеские|" ..
            "вражеских|союзников|противников",
        resource = "мана|ману|маны|энергия|энергию|ярость|ресурс|ресурсы",
        icon = "значок|значки|иконка|иконки|индикатор|индикаторы",
        castbar = "полоса заклинаний|полосу заклинаний|полоса произнесения|полосу произнесения",
        portrait = "портрет|портрета",
        background = "фон|фона",
        chat = "чат|чата|чате|чатом",
        minimap = "миникарта|миникарту|миникарты|мини карта|мини карту",
        bags = "сумки|сумку|сумок|рюкзак|инвентарь",
        nameplates = "индикаторы здоровья|именные пластины",
        meter = "счётчик урона|счетчик урона|измеритель урона",
        actionbars = "панели команд|панель команд",
        cooldowns = "перезарядка|перезарядки|время восстановления",
        quests = "задания|заданий",
        classresources = "ресурсы класса|руны",
        auraDetail = "таймер|таймеры|границу|границы|рамку баффа|свечение|заряды|длительность|фильтр|фильтры",
        tab = "вкладка|вкладки|вкладок",
        suiteDetail = "кнопка|кнопки|кнопок|ящик|рисунок|тень|тени|подсказка|цвет",
    },
    { -- koKR
        roundDirection = "올림|내림",
        roundVerb = "반올림|버림",
        roundTime = "초|시간|숫자|타이머",
        roundOther = "모서리|내림차순|오름차순",
        request = "싶어요|싶습니다|어디|왜|어떻게|작아요|작습니다|너무",
        grammar = "하고|싶어요|싶습니다|어디서|싶어|설정은|있나요",
        player = "플레이어",
        target = "대상",
        focus = "주시 대상|주시대상",
        pet = "소환수|야수",
        boss = "우두머리|보스",
        arena = "투기장",
        targettarget = "대상의 대상|대상의대상",
        focustarget = "주시 대상의 대상|주시대상의대상",
        pettarget = "소환수의 대상|소환수의대상",
        group = "파티|파티원|공격대|그룹",
        size = "크기|크게|작게|작아요|작습니다|확대|축소",
        text = "글꼴|글자|텍스트",
        numbers = "숫자",
        health = "체력|생명력",
        name = "이름",
        move = "옮기|이동|움직이",
        missing = "안 보이|안보이|보이지 않|사라|안 보이나요",
        opacity = "투명|불투명도",
        buff = "강화 효과|강화효과|버프",
        debuff = "약화 효과|약화효과|디버프",
        hide = "숨기|숨겨",
        show = "표시|보이게",
        horizontal = "나란히|가로",
        vertical = "세로|위아래",
        qualifier = "만 표시|효과만|버프만|내 강화 효과|내 버프|제외|전투|동안|아군|적 대상|적대|우호",
        resource = "마나|기력|분노|자원",
        icon = "아이콘|지시기|표시기",
        castbar = "시전바|시전 바",
        portrait = "초상화",
        background = "배경",
        chat = "채팅|대화창",
        minimap = "미니맵|미니 맵",
        bags = "가방|배낭|소지품",
        nameplates = "이름표|이름 표시",
        meter = "피해량 측정|피해량 미터|공격력 측정",
        actionbars = "행동 단축바|행동단축바",
        cooldowns = "재사용 대기시간|재사용대기시간",
        quests = "퀘스트|임무 추적",
        classresources = "직업 자원|룬|연계 점수",
        auraDetail = "타이머|테두리|빛남|중첩|지속시간|필터",
        tab = "탭",
        suiteDetail = "버튼|서랍|그림|그림자|툴팁|색상",
    },
    { -- zhCN
        roundDirection = "向上取整|向下取整|往上取整|往下取整",
        roundVerb = "取整|进位|舍去|四舍五入",
        roundTime = "数字|秒|时间|倒计时",
        roundOther = "圆角",
        request = "我|想|怎么|如何|为什么|隐藏|显示|太小|太大",
        grammar = "我|想|把|让|的|在|设置|哪里|怎么|如何",
        player = "玩家",
        target = "目标",
        focus = "焦点",
        pet = "宠物",
        boss = "首领|头目",
        arena = "竞技场",
        targettarget = "目标的目标",
        focustarget = "焦点的目标",
        pettarget = "宠物的目标",
        group = "队伍|小队|团队|队伍成员",
        size = "大小|尺寸|调大|调小|放大|缩小|太小|太大",
        text = "文字|字体",
        numbers = "数字|数值",
        health = "生命|血量|生命条",
        name = "名字|姓名|名称",
        move = "移动|拖动",
        missing = "看不到|不见了|消失",
        opacity = "透明|不透明度",
        buff = "增益|增益效果|强化效果",
        debuff = "减益|减益效果|负面效果",
        hide = "隐藏",
        show = "显示",
        horizontal = "并排|横向|横着",
        vertical = "纵向|竖向|竖着",
        qualifier = "只|仅|只有|自己|我的增益|我的减益|战斗|除了|除外|期间|友方|敌方|友善|敌对",
        resource = "法力|能量|怒气|资源",
        icon = "图标|指示器",
        castbar = "施法条|读条",
        portrait = "头像",
        background = "背景",
        chat = "聊天|聊天框",
        minimap = "小地图|迷你地图",
        bags = "背包|包裹|行囊",
        nameplates = "姓名板|血条",
        meter = "伤害统计|伤害计量|伤害计量器",
        actionbars = "动作条|技能栏",
        cooldowns = "冷却|冷却管理",
        quests = "任务|任务追踪",
        classresources = "职业资源|符文|连击点",
        auraDetail = "计时器|计时|边框|发光|层数|持续时间|过滤",
        tab = "标签|页签",
        suiteDetail = "按钮|抽屉|装饰|阴影|提示|颜色",
    },
    { -- zhTW
        roundDirection = "無條件進位|無條件捨去|向上取整|向下取整",
        roundVerb = "取整|進位|捨去|四捨五入",
        roundTime = "數字|秒|時間|倒數",
        roundOther = "圓角",
        request = "我|想|怎麼|如何|為什麼|隱藏|顯示|太小|太大",
        grammar = "我|想|把|讓|的|在|設定|哪裡|怎麼|如何",
        player = "玩家",
        target = "目標",
        focus = "專注目標|焦點",
        pet = "寵物",
        boss = "首領|頭目",
        arena = "競技場",
        targettarget = "目標的目標",
        focustarget = "專注目標的目標|焦點的目標",
        pettarget = "寵物的目標",
        group = "隊伍|小隊|團隊|隊伍成員",
        size = "大小|尺寸|調大|調小|放大|縮小|太小|太大",
        text = "文字|字型|字體",
        numbers = "數字|數值",
        health = "生命|血量|生命條",
        name = "名字|姓名|名稱",
        move = "移動|拖動",
        missing = "看不到|不見了|消失",
        opacity = "透明|不透明度",
        buff = "增益|增益效果|強化效果",
        debuff = "減益|減益效果|負面效果",
        hide = "隱藏",
        show = "顯示",
        horizontal = "並排|橫向|橫著",
        vertical = "縱向|直向|直排",
        qualifier = "只|僅|只有|自己|我的增益|我的減益|戰鬥|除了|除外|期間|友方|敵方|友善|敵對",
        resource = "法力|能量|怒氣|資源",
        icon = "圖示|圖標|指示器",
        castbar = "施法條|讀條",
        portrait = "頭像",
        background = "背景",
        chat = "聊天|聊天框",
        minimap = "小地圖|迷你地圖",
        bags = "背包|包裹|行囊",
        nameplates = "名條|血條",
        meter = "傷害統計|傷害計量|傷害計量表",
        actionbars = "快捷列|動作條|技能列",
        cooldowns = "冷卻|冷卻管理",
        quests = "任務|任務追蹤",
        classresources = "職業資源|符文|連擊點",
        auraDetail = "計時器|計時|邊框|發光|層數|持續時間|過濾",
        tab = "標籤|頁籤",
        suiteDetail = "按鈕|抽屜|裝飾|陰影|提示|顏色",
    },
}
local NATIVE_LANGUAGES = { enUS = 1, deDE = 2, esES = 3, frFR = 4, itIT = 5, ptBR = 6, ruRU = 7, koKR = 8, zhCN = 9, zhTW = 10 }

local NATURAL_WORDS = {
    tab = "tab|tabs|reiter", suiteDetail = "button|buttons|drawer|artwork|shadow|tooltip|color|colour",
    chat = "chat|chat frame|chatfenster", minimap = "minimap|minikarte", bags = "bag|bags|backpack|taschen",
    nameplates = "nameplate|nameplates|name plate|namensplaketten", meter = "damage meter|dps meter|healing meter|schadensmesser",
    actionbars = "action bar|action bars|aktionsleisten", cooldowns = "cooldown|cooldowns|cdm|abklingzeiten",
    quests = "quest|quests", classresources = "rune|runes|combo|essence|class resources|klassenressourcen",
    foreign = "tooltip|cursor|data texts|datatexts",
    auraDetail = "filter|filters|swipe|glow|stack|stacks|timer|timers|border|borders",
    request = HUMAN_REQUEST_WORDS, detail = HUMAN_DETAIL_WORDS, other = HUMAN_OTHER_CONTEXT_WORDS,
    qualifier = HUMAN_QUALIFIER_WORDS, resource = HUMAN_RESOURCE_WORDS,
    player = "player|playerframe|spieler|spielerframe|spielerbalken|spielerrahmen|character frame",
    target = "target|targetframe|ziel|zielframe|zielrahmen|zielbalken",
    focus = "focus|focusframe|fokus|fokusframe", pet = "pet|petframe|begleiter", boss = "boss|bosses|bossframe", arena = "arena|arenaframe",
    focustarget = "focus target|fokusziel|fokus ziel|focustarget", targettarget = "target of target|ziel des ziels|targettarget",
    pettarget = "pet target|pettarget|begleiterziel",
    group = "party|raid|group members|gruppenmitglieder|gruppenrahmen|gruppenframes|gruppe|schlachtzug",
    size = "size|bigger|smaller|small|big|groesser|groesse|klein|kleiner|schriftgroesse",
    text = "text|font|schrift|schriftgroesse", numbers = "numbers|number|lebenszahl|lebenszahlen|zahlen",
    health = "health|healthbar|health bars|lebensbalken|hp|lebenszahl|lebenszahlen|lebenstext",
    name = "name|names|namen", move = "move|drag|verschieben|bewegen|positionieren",
    missing = "missing|disappeared|invisible|not see|cant see|cannot see|can t i see|can i not see|nicht|verschwunden|unsichtbar",
    opacity = "opacity|transparent|transparency|durchsichtig|durchsichtigkeit",
    buff = "buff|buffs|aura|auras", debuff = "debuff|debuffs", icon = "icon|icons|symbol|symbols",
    hide = "hide|ausblenden", show = "show|anzeigen", horizontal = "side by side|nebeneinander|horizontal", vertical = "untereinander|vertical",
}
local NATIVE_ALIAS_TERMS = {
    player = "player|player frame", target = "target|target frame", focus = "focus|focus frame", pet = "pet|pet frame",
    boss = "boss|boss frame", arena = "arena|arena frame", targettarget = "target of target|targettarget",
    focustarget = "focus target|focustarget", pettarget = "pet target|pettarget", group = "party|raid|group frames|group layout",
    size = "size|width|height|scale|font size", text = "text|font|font size", numbers = "text|health text|font size",
    health = "health|health text|health bar", name = "name|name text", move = "move|edit mode|position|anchor",
    missing = "hidden|visible|enabled", opacity = "opacity|alpha|transparency", resource = "power|mana|power text",
    buff = "buff|buffs|unit auras", debuff = "debuff|debuffs|unit auras", icon = "icon|indicator|status indicator",
    hide = "hide|hidden|visible", show = "show|visible|enabled", horizontal = "horizontal|growth|group layout",
    vertical = "vertical|growth|group layout", castbar = "castbar|cast bar", portrait = "portrait", background = "background",
    chat = "chat|chat frame", minimap = "minimap", bags = "bags|bag|inventory|backpack",
    nameplates = "nameplate|nameplates", meter = "damage meter|healing meter", actionbars = "action bars|action bar",
    cooldowns = "cooldown|cooldown manager", quests = "quest|quest tracker", classresources = "class resources|classpower",
}
local NATIVE_OTHER = { chat = true, minimap = true, bags = true, nameplates = true, meter = true,
    actionbars = true, cooldowns = true, quests = true, classresources = true }
local NATIVE_DETAIL = { suiteDetail = true, auraDetail = true, castbar = true, portrait = true, background = true, icon = true, buff = true, debuff = true }
for _, language in ipairs(NATIVE_QUERY_WORDS) do
    local grammar = language.grammar
    if grammar then
        for word in grammar:gmatch("[^|]+") do Data.QUERY_SOFT_STOP_WORDS[word] = true end
    end
end
local preNativeAdditions = #aliasAdditions
local naturalWordsExpanded = false
local function EnsureNaturalWords()
    if naturalWordsExpanded then return end
    naturalWordsExpanded = true
    for _, language in ipairs(NATIVE_QUERY_WORDS) do
        for kind, words in pairs(language) do
            if kind ~= "grammar" then
                NATURAL_WORDS[kind] = (NATURAL_WORDS[kind] and (NATURAL_WORDS[kind] .. "|") or "") .. words
                if NATIVE_OTHER[kind] then NATURAL_WORDS.other = NATURAL_WORDS.other .. "|" .. words end
                if NATIVE_DETAIL[kind] then NATURAL_WORDS.detail = NATURAL_WORDS.detail .. "|" .. words end
            end
        end
    end
end

-- Fold once, when Text is available on the first query. Compact scripts match
-- native stems (Korean particles included); Latin/Cyrillic words keep boundaries.
local naturalQueryLexicon, naturalQueryLocale, naturalQueryJob
local function FoldNaturalWords(job, source, deadline)
    while true do
        if not job.words then
            local kind, words = next(source, job.kind)
            if not kind then return true end
            job.kind, job.words, job.list, job.seen = kind, words:gmatch("[^|]+"), {}, {}
        end
        local word = job.words()
        if not word then
            if job.phase == 2 then job.normalized[job.kind] = job.list end
            job.words = nil
        elseif job.phase == 2 or job.kind ~= "grammar" then
            word = M.Search.Text.NormalizeSearchText(word)
            if job.phase == 1 then
                local kinds = job.meanings[word] or {}
                kinds[job.kind] = true
                if NATIVE_OTHER[job.kind] then kinds.other = true end
                if NATIVE_DETAIL[job.kind] then kinds.detail = true end
                job.meanings[word] = kinds
            elseif word ~= "" and not job.seen[word] and (not job.meanings[word] or job.meanings[word][job.kind]) then
                local compact = word:find("[\227-\237][\128-\191][\128-\191]")
                job.list[#job.list + 1] = { needle = compact and word or (" " .. word .. " "), compact = compact }
                job.seen[word] = true
            end
        end
        if deadline and debugprofilestop() >= deadline then return false end
    end
end
local function NaturalQueryLexicon(deadline)
    local locale = MSUF.LOCALE or "enUS"
    if naturalQueryLexicon and naturalQueryLocale == locale then return naturalQueryLexicon end
    EnsureNaturalWords()
    local job = naturalQueryJob
    if not job or job.locale ~= locale then
        local native = locale == "esMX" and "esES" or (locale == "enGB" and "enUS" or locale)
        job = { locale = locale, phase = 1, preferred = NATIVE_QUERY_WORDS[NATIVE_LANGUAGES[native]] or {}, meanings = {}, normalized = {} }
        naturalQueryJob = job
    end
    if job.phase == 1 then
        if not FoldNaturalWords(job, job.preferred, deadline) then return nil end
        job.phase, job.kind, job.words = 2, nil, nil
    end
    if not FoldNaturalWords(job, NATURAL_WORDS, deadline) then return nil end
    naturalQueryLexicon, naturalQueryLocale, naturalQueryJob = job.normalized, locale, nil
    return naturalQueryLexicon
end
function Data.AdvanceNaturalQueryLexicon(deadline)
    return NaturalQueryLexicon(deadline) ~= nil
end
function Data.ClearNaturalQueryCache()
    naturalQueryLexicon, naturalQueryLocale, naturalQueryJob = nil, nil, nil
end

local function NaturalWordMatch(q, words)
    local bestStart, bestEnd, bestLength = nil, nil, 0
    for _, word in ipairs(words) do
        local first, last = q:find(word.needle, 1, true)
        if first and #word.needle > bestLength then
            bestStart, bestEnd, bestLength = first, last, #word.needle
            if not word.compact then bestStart, bestEnd = first + 1, last - 1 end
        end
    end
    return bestStart, bestEnd
end
local NATURAL_UNITS = { "focustarget", "targettarget", "pettarget", "player", "target", "focus", "pet", "boss", "arena" }
local function NaturalUnit(q, lexicon)
    local unit, first, last, length = nil, nil, nil, 0
    for _, key in ipairs(NATURAL_UNITS) do
        local startAt, endAt = NaturalWordMatch(q, lexicon[key])
        if startAt and endAt - startAt + 1 > length then
            unit, first, last, length = key, startAt, endAt, endAt - startAt + 1
        end
    end
    if unit then
        for _, key in ipairs(NATURAL_UNITS) do
            for _, word in ipairs(lexicon[key]) do
                local offset = 1
                while true do
                    local startAt, endAt = q:find(word.needle, offset, true)
                    if not startAt then break end
                    offset = startAt + 1
                    if not word.compact then startAt, endAt = startAt + 1, endAt - 1 end
                    if startAt < first or endAt > last then return nil, true end
                end
            end
        end
    end
    return unit
end
-- Both directions open one switch. A bare "round" also describes the shape of frames.
local AURA_ROUNDING = { settingKey = "auras3.shared.roundUpDurationText" }
local function AuraRoundingQuery(Has, normalized)
    local direction, down = Has("roundDirection"), Has("roundDown")
    if not direction and not down and not Has("roundVerb") then return false end
    if not Has("numbers") and not Has("roundTime") then
        -- German "abrunden" also describes the corners of a frame, including compound frame names.
        if Has("roundShape") or normalized:find("rahmen", 1, true) then return false end
        if not direction then
            if Has("icon") then return false end
            if not Has("cooldowns") and not (down and (normalized == "abrunden" or Has("buff") or Has("debuff"))) then return false end
        end
    end
    return not (Has("roundOther") or Has("health") or Has("resource") or Has("castbar") or Has("actionbars") or Has("classresources"))
end
function Data.NaturalQueryTarget(normalized)
    local q, lexicon = " " .. normalized .. " ", NaturalQueryLexicon()
    local function Has(kind) return NaturalWordMatch(q, lexicon[kind]) ~= nil end
    if MSUF.Client.IsRetail and AuraRoundingQuery(Has, normalized) then return AURA_ROUNDING end
    local bar = normalized:match("^bar (%d+) button size$") or normalized:match("^button size bar (%d+)$")
        or normalized:match("^bigger buttons bar (%d+)$") or normalized:match("^leiste (%d+) tastengroesse$")
    if bar and tonumber(bar) >= 1 and tonumber(bar) <= 12 then return { settingKey = "msufsuite.actionbars.bar" .. bar .. "Size" } end
    local window = normalized:match("^hide combat timer window ([1-5])$") or normalized:match("^hide combat timer in window ([1-5])$")
        or normalized:match("^hide clock window ([1-5])$") or normalized:match("^kampfuhr fenster ([1-5]) ausblenden$")
    if window then return { settingKey = "msufsuite.damageMeter.w" .. window .. "HideHeaderTimer" } end
    if not Has("request") and not Has("size") then return nil end
    if Has("qualifier") then return nil end
    local unit, ambiguous = NaturalUnit(q, lexicon)
    if ambiguous then return nil end
    local group, size = Has("group"), Has("size")
    local text = Has("text") or Has("numbers") or Has("name")
    local detail, resource = Has("detail"), Has("resource")
    if Has("other") then
        if unit or group or detail or resource or Has("foreign") then return nil end
        local domains = 0
        for kind in pairs(NATIVE_OTHER) do if Has(kind) then domains = domains + 1 end end
        if domains ~= 1 or not size then return nil end
        -- These targets are used only when an available Suite row actually owns
        -- the setting. Missing addons/clients still fail through the normal index.
        if Has("minimap") and not text and not Has("tab") then return { settingKey = "msufsuite.minimap.size" } end
        if Has("bags") and not text and not Has("tab") then return { settingKey = "msufsuite.bags.windowScale" } end
        if Has("chat") and text and not Has("name") then
            return { settingKey = Has("tab") and "msufsuite.chat.tabFontSize" or "msufsuite.chat.fontSize" }
        end
        return nil
    end
    -- A short, unqualified unit-size phrase is as clear as a full request.
    if not Has("request") and not (unit and size and not text and not detail and not resource) then return nil end
    if group and not detail and not text and (Has("horizontal") or Has("vertical")) then
        return { pageKey = "gf_layout", controlSuffix = Has("vertical") and ".field.growth.option.down" or ".field.growth.option.right" }
    end
    if size and text and not detail then
        if group then return { pageKey = "gf_layout" } end
        if Has("numbers") or Has("health") then return { pageKey = unit and ("uf_" .. unit) or "uf_player" } end
        if unit and Has("name") then return { settingKey = unit .. ".nameFontSize" } end
        return { pageKey = unit and ("uf_" .. unit) or "opt_fonts" }
    end
    if unit and not detail and not text and not resource and (size or Has("move")) then return { pageKey = "uf_" .. unit } end
    if unit and not detail and not text and not resource and Has("missing") then return { settingKey = unit .. ".enabled" } end
    if not group and not text and not detail and not resource and Has("opacity") and Has("health") then
        return { settingKey = (unit or "player") .. ".hpBarAlpha" }
    end
    if unit and not group and not text and not size and not Has("icon") and not Has("auraDetail") and (Has("buff") or Has("debuff")) then
        local lane = Has("debuff") and "debuff" or "buff"
        if Has("hide") or Has("show") then return { settingKey = "auras3." .. unit .. "." .. lane .. ".visible" } end
    end
end

-- A request may put the unit before or after its subject. Reduce only a
-- complete, unambiguous request to an existing search phrase. Extra details
-- (such as "only in combat", "stacks" or "enemy nameplates") stay searchable.
local requestFiller = KeySetFromWords [[
    how can could would you please do does i me my want like to where find is are the a an for on of in as
    frame frames rahmen setting settings einstellung einstellungen pls plz why too by get there way
    des zu weshalb warum instead stattdessen vom used fuer while um
    wie wo kann koennte ich du bitte mir moechte will finde ist der den dem die das mein meine meinen meinem meiner meines beim auf im von am
]]
local requestActions = KeySetFromWords [[
    show display hide remove enable disable turn switch off toggle see schalte blende zeige zeigt verstecken aktiviere deaktiviere
    aus ein an ausblenden einblenden anzeigen einschalten ausschalten aktivieren deaktivieren
]]
local requestChanges = KeySetFromWords [[
    change set make adjust use put configure aendere aendern machen mache stelle einstellen benutzen verwenden konfiguriere konfigurieren
]]
-- Query-only vocabulary. Do not copy these words into every indexed setting.
-- Keep unrecognized qualifiers in the request, including in unspaced scripts.
local function BuildQuestionWords()
    local dictionary, compact = {}, {}
    local function Add(key, words)
        for word in words:gmatch("%S+") do
            dictionary[word] = key
            if word:byte() >= 227 then
                local head = word:sub(1, 3)
                compact[head] = math.max(compact[head] or 0, #word)
            end
        end
    end
    -- Source words use the same accent and case folding as NormalizeSearchText.
    local vocabulary = [[
threat=aggroanzeige bedrohungsanzeige aggroeinstellungen amenaza amenazas menace menaces minaccia minacce ameaca угрозы угроза
threat=угрозу угрозой агро аггро 어그로 위협 仇恨 仇恨值
border=borde bordes bordure contour bordo contorno borda рамка рамку рамки граница 테두리 边框 邊框
color=cor cores couleur couleurs colore colori colores цвет цвета цветом 색상 색 颜色 顏色
nameplates=plater kuinameplates tidyplates threatplates neatplates placas plaquetas targhette неймплейты неймплейтах индикаторы 이름표 姓名板 名条 名條
cooldown=cdown reutilizacion recarga recargas recupero ricarica перезарядка перезарядки восстановление восстановления откат отката кд
cooldown=кулдаун кулдауна кулдаунов 쿨 쿨타임 재사용 대기시간 冷却 冷卻
cooldown_pulse=dcp doomcooldownpulse doomcdpulse doomcooldown cooldownpulse cooldownpuls cdpulse cdpuls abklingzeitpuls
cooldown_flash=cooldownflash cooldownblitz
pulse=pulses pulsating pulso pulsos pulsacion pulsation impulsion impulso pulsazione пульс импульс пульсация всплывает 펄스 脉冲 脈衝 弹出 彈出 跳出
middle=mitten centro mitad milieu ecran schermo pantalla tela центре центр середине середина экрана 화면 중앙 가운데 屏幕 屏幕中央 中间 中間 中央 畫面 萤幕 螢幕
ready=ablauf abgelaufen abklingt auslaeuft auslaufen rdy recharged refreshed listo lista disponible disponibles termina termine acaba
ready=acabe pret prete terminee finit fin pronto pronta pronti disponivel acabar готова готов готово готовы доступно доступна
ready=закончится закончился заканчивается откатилось кончится 준비 완료 끝나 끝났 끝날 돌아오 돌아왔 结束 結束 好了 可用 就绪 就緒 转好 轉好 恢复 恢復 完毕 完畢
spell=hechizo hechizos habilidad habilidades competence competences magia incantesimo abilita habilidade feitico заклинание
spell=заклинания способность способности умение умения навык 기술 스킬 주문 技能 法术 法術 招式
flash=flashing flashes blitz blinkt blitzt aufblitzt aufleuchten aufleuchtet aufblinkt aufblitzen aufblitz destello parpadear parpadee
flash=parpadeo clignoter clignote eclair lampo lampeggiare piscar pisque вспышка мигать мигал мигание 번쩍 깜빡 闪 闪烁 閃 閃爍
glow=glowing gluehen leuchtend aufgluehen brillar brillo iluminar resplandor brille lueur surbrillance illuminer brillare
glow=bagliore brilho brilhar свечение подсветка подсветку подсветить светилась 발광 빛나 강조 发光 發光 高亮 亮起
sound=chime sfx klingeln geraeusch sonido sonidos escuchar suene son sons entendre suono suoni sentire som ouvir tocar звук
sound=звуковой сигнал услышать 소리 사운드 알림음 声音 聲音 音效 提示音 响铃 響鈴
voice=vorlesen ansagen voz voix voce голос голосом 음성 语音 語音 朗读 朗讀
icon=icono iconos icone icona значок иконку иконка значка иконки 아이콘 图标 圖示 圖標
combat=combate combattimento бою боя бой 전투 战斗 戰鬥
size=tamano taille dimensione dimensioni tamanho размер размера 크기 大小 尺寸
duration=duracion duree durata duracao длительность 지속시간 持续时间 持續時間
position=posicion positionner posizione posicao положение позиция позицию 위치 位置
party=gruppenfenster gruppenfenstern gruppenframes grupo groupe gruppo группы группе группу группа 파티 队伍 小队 隊伍 小隊
raid=incursion banda raide рейда рейд рейде 공격대 团队 團隊
spacing=espaciado espacio separacion espacement espace distanza spaziatura espacamento расстояние интервал отступ отступы расстояния 간격 间距 間距 距离 距離
width=ancho largeur larghezza largura ширина ширину 너비 폭 宽度 寬度
height=alto altura hauteur altezza высота высоту 높이 高度
name=nombre nombres nom noms nome nomi nomes имя имена имен имени название 이름 名称 名字 名稱 姓名
font=fuente police carattere fonte шрифт шрифта 글꼴 字体 字體 型別
health=salud vida sante vie salute жизни здоровья здоровье хп 생명력 체력 血量 生命值 血量值
percent=porcentaje pourcentage percentuale porcentagem проценты процентах процент 퍼센트 백분율 百分比 百分数 百分數
buffs=beneficios ameliorations potenziamenti баффы усиления 버프 增益 增益效果
debuffs=perjuicios affaiblissements penalita penalidades дебаффы ослабления 디버프 减益 減益 负面效果 負面效果
healing=sanacion soins cura лечение исцеление 치유 治疗 治療
incoming=entrante entrantes entrants previste recebida входящее входящего 받는 预估 預估 即将受到的 即將受到的
range=alcance portee portata радиус расстоянии дальности 사거리 范围 範圍
solo=solitario seul sozinho одиночку один 혼자 单人 單人
show=mostrar ver afficher voir apparire mostrare exibir показать показывать включить отображать 표시 띄우 显示 顯示 开启 開啟
hide=ocultar esconder masquer cacher nascondere скрыть отключить убрать 숨기 隐藏 隱藏 关闭 關閉
bags=bagnon adibags betterbags baganator arkinventory inventorian combuctor onebag3 onebag inventario bolsas sacs borse сумки сумок 가방 背包
minimap=sexymap chinchilla basicminimap minimapa minicarte minimappa миникарта миникарты 미니맵 小地图 小地圖
action_bars=bartender bartender4 bt4
damage_meter=skada recount tinydps
tooltips=tiptac tiptacreborn tinytip
chat=prat prat3 chatter
player_castbar=quartz gnosis
party_frames=vuhdo healbot healbotcontinued
unit_frames=suf pitbull pitbull4
cooldown_manager=arcui ayijecdm cdmanager cooldownsmanager
]]
    for key, words in vocabulary:gmatch("([%w_]+)=([^\n]+)") do Add((key:gsub("_", " ")), words) end
    Add("", [[
        este dell degli vejo membres miembros membri membros jouer проиграть
        넣어 바꾸 하려 해요 바꾸려 보여 표시해 주세요
        donde como cuando quiero puedo encontrar estan ajustes opciones configuracion del en al el la las los de se
        que mi mis una uno un para por hacer haga aparece aparezca tiempo nuevo entre cambiar modificar marcos cuadros
        marco hay activar ou comment est sont puis je trouver reglages parametres quand lorsque faire fais mon mes ma
        le les des du sur au une l d qu il elle a dans pour voudrais veux changer modifier cadres cadre activer
        nouveau dove come posso trovo trovare sono impostazioni opzioni quando voglio vorrei far fare alla dello della
        nel i gli di per da e si cambiare modificare tra riquadri onde estao configuracoes opcoes quero fazer meu
        minha o os as ao no na do dos das um uma em ficar estiver mudar alterar quadros molduras как где какие
        настройки настроить найти изменить сделать мне у меня на по при в во для из когда чтобы снова я хочу есть
        можно только между рамками рамок включается появляется ли если после 설정 설정은 설정을 어디 어디서 어떻게 하나요 있나요 에서 에 을 를 이
        가 은 는 의 로 으로 때 만 면 나면 려면 지 게 고 을까 요 프레임 怎么 怎麼 如何 哪些 哪里 哪裡 在 哪 儿 兒 有 找 可以 我 想 要 让 讓 当 當 时 時 了 后 後 一下 再次 重新 的 和
        设置 設定 設置 选项 選項 播放 修改 更改 调整 調整 框架 只 中
        管理器 完成 完 畢 后能 能 可否 改成 改为 改為
    ]])
    return dictionary, compact
end

local questionWords, compactHeads
local function SplitCompact(word)
    local pos, parts = 1, {}
    while pos <= #word do
        local limit = compactHeads[word:sub(pos, pos + 2)]
        if not limit then return end
        local stop = math.min(pos + limit - 1, #word)
        local term
        while stop >= pos + 2 do
            term = questionWords[word:sub(pos, stop)]
            if term then break end
            stop = stop - 3
        end
        if not term then return end
        if term ~= "" then parts[#parts + 1] = term end
        pos = stop + 1
    end
    return table.concat(parts, " ")
end

-- Preserve literal names of supported integrations. Only compare an addon
-- to one of our features when the user asks for an equivalent.
local comparisons = {
    dominos = "action bars", grid2 = "party frames", details = "damage meter", weakauras = "cooldown",
    tellmewhen = "cooldown", wa = "cooldown", tmw = "cooldown", omnicc = "countdown",
}
local comparisonWords = KeySetFromWords [[
    like similar alternative equivalent replacement something addon addons instead replace same feature what
    wie sowas aehnlich ersatz vergleichbar etwas so statt bei fuer zum von ein einen eine einem
]]
function Data.QuestionWords(text)
    if not questionWords then questionWords, compactHeads = BuildQuestionWords() end
    if not text:find(" ", 1, true) and not text:find("[\227-\237]") then
        if text == "omnicc" then return "cooldown countdown" end
        if text == "gruppeneditor" then return "party frames" end
        local single = questionWords[text]
        return single and single ~= "" and single or text
    end
    local source = text
    -- Only a request for the entire editor should jump to the page.
    if text:find("party", 1, true) or text:find("gruppe", 1, true) or text:find("raid", 1, true) then
        if text == "gruppeneditor oeffnen" then return "party frames" end
        local group = text:match("^edit (%a+) frames$") or text:match("^edit (%a+) frames locally$")
            or text:match("^elvui (%a+) frames$") or text:match("^(%a+) editor$")
        if group == "party" or group == "raid" then return group .. " frames" end
    end
    if text:find("doom", 1, true) then
        text = text:gsub("%f[%a]doom s ", "doom "):gsub("%f[%a]doom cooldown pulse%f[%A]", "dcp")
            :gsub("%f[%a]doom cooldownpulse%f[%A]", "dcp"):gsub("%f[%a]doom cd pulse%f[%A]", "dcp")
        if text:find("puls", 1, true) then text = text:gsub("%f[%a]doom%f[%A]", "dcp") end
    end
    if text:find("cd", 1, true) and text:find("[\227-\237]") then text = text:gsub("%f[%a]cdm?%f[%A]", " cooldown ") end
    if text:find("shadowed unit frames", 1, true) then text = text:gsub("%f[%a]shadowed unit frames%f[%A]", "suf") end
    if text:find("omni cc", 1, true) then text = text:gsub("%f[%a]omni cc%f[%A]", "omnicc") end
    if text:find("weak auras", 1, true) then text = text:gsub("%f[%a]weak auras%f[%A]", "weakauras") end
    if text:find("elon manager", 1, true) then text = text:gsub("%f[%a]elon manager%f[%A]", "cdmanager") end
    -- French "sort" is also an English verb. Only translate it with a French determiner.
    local translated, compare, addon, previous
    local words = {}
    for word in text:gmatch("%S+") do
        local term = questionWords[word]
        if word == "sort" and (previous == "mon" or previous == "un" or previous == "le")
            or word == "sorts" and (previous == "mes" or previous == "les") then term = "spell" end
        previous = word
        if not term and word:byte() >= 227 then term = SplitCompact(word) end
        if comparisons[word] then addon = word end
        if comparisonWords[word] then compare = true end
        if (term and term ~= "" and term ~= word) or word == "aggro" or word == "agro" then translated = true end
        if term ~= "" then words[#words + 1] = term or word end
    end
    if addon and (compare or addon == "omnicc" or text:find("ready", 1, true) or text:find("cooldown", 1, true)) then
        translated = true
    else addon = nil end
    if not translated then return source end
    if text:find("%f[%a]import%f[%A]") or text:find("profile", 1, true) or text:find("skin", 1, true) then return source end
    local result = {}
    for _, word in ipairs(words) do
        if word == addon then word = comparisons[word] end
        if not (comparisonWords[word] or requestFiller[word] or requestChanges[word] or word == "gibt" or word == "es") then
            if word ~= result[#result] then result[#result + 1] = word end
        end
    end
    local phrase = table.concat(result, " ")
    if addon == "omnicc" then
        if phrase:find("finish", 1, true) or phrase:find("flash", 1, true) then return "cooldown flash" end
        if phrase == "countdown" or phrase == "countdown text" or phrase == "countdown countdown text" then return "cooldown countdown" end
    end
    return phrase ~= "" and phrase or source
end

-- Keep qualifiers like enemy, pet, only and combat. An unknown detail must
-- not collapse a specific question to a switch for the whole module.
-- A feature question can have several useful answers. Resolve the names
-- below against the current filtered records, never against saved settings.
local function BuildFeatureQuestions()
    local guideKeys = {
        resurrection = "msufsuite.battleRes.enabled", lust = "msufsuite.groupBloodlust.enabled",
        border = "general.aggroOutlineMode", color = "general.aggroBorderColor", preview = "general.aggroBorderTest",
        roles = "general.aggroMode", party = "gf_party.threatText", raid = "gf_raid.threatText",
        percent = "target.showThreatIndicator", corner = "gf_party.ciAggroColorR",
        platePercent = "msufsuite.nameplates.enemyExtraTextThreat", plateBorder = "msufsuite.nameplates.enemyHighlightAggroColor",
        glowColor = "msufsuite.nameplates.enemyThreatHighlightColor",
        plates = "msufsuite.nameplates.enemyHighlightAggro", glow = "msufsuite.nameplates.threatHighlight",
        flash = "msufsuite.nameplates.enemyAggroPulse", fill = "msufsuite.nameplates.enemyAggroFillEnabled",
        tint = "msufsuite.nameplates.enemyAggroFillColor", warning = "msufsuite.damageMeter.threatWarning",
        tooltip = "msufsuite.tooltipDetails.unitThreatPercent",
        pulse = "msufsuite.cooldownManager.ess_readyPulse", light = "msufsuite.cooldownManager.ess_readyGlow",
        bling = "msufsuite.cooldownManager.ess_bling", combat = "msufsuite.cooldownManager.pulseCombat",
        size = "msufsuite.cooldownManager.pulseSize", hold = "msufsuite.cooldownManager.pulseHold",
        motion = "msufsuite.cooldownManager.pulseMotion", x = "msufsuite.cooldownManager.pulseX",
        name = "msufsuite.cooldownManager.pulseName", charges = "msufsuite.cooldownManager.pulseCount",
        countdown = "msufsuite.cooldownManager.ess_cdText", flashStyle = "msufsuite.cooldownManager.ess_flashStyle",
        flashTime = "msufsuite.cooldownManager.ess_flashTime", flashColor = "msufsuite.cooldownManager.ess_flashColor",
        y = "msufsuite.cooldownManager.pulseY", sound = "suiteCDMSpell.sound", voice = "suiteCDMSpell.tts",
        ready = "suiteCDMSpell.readyMode", channel = "msufsuite.cooldownManager.soundChannel",
        mute = "msufsuite.cooldownManager.muteSounds", module = "msufsuite.cooldownManager.enabled",
    }
    guideKeys.replacement = "suiteCDMSpell.overrideSound"
    local function Family(module, names)
        local list = {}
        for suffix in names:gmatch("%S+") do
            local name = module .. "." .. suffix
            guideKeys[name] = "msufsuite." .. name
            list[#list + 1] = name
        end
        return list
    end
    local fonts = Family("minimap", "infoLocationFont infoClockFont infoCoordinatesFont infoFPSFont infoLatencyFont " ..
        "infoDurabilityFont infoWeatherFont infoCalendarDayFont infoDifficultyFont")
    local colors = Family("actionbars", "borderColor slotColor interactionColor assistColor swipeColor rangeColor usableColor " ..
        "noPowerColor unusableColor keybindColor macroColor countColor cooldownColor")
    Data.GuideNames = {}
    for name, key in pairs(guideKeys) do Data.GuideNames[key] = name end
    local sharedList = { "resurrection", "lust" }
    local threatList = { "border", "color", "percent", "party", "raid", "glow", "plates", "flash", "fill",
        "tint", "roles", "corner", "tooltip", "warning", "preview", "platePercent", "plateBorder", "glowColor" }
    local readyList = { "pulse", "light", "bling", "sound", "voice", "ready", "combat", "size", "hold",
        "motion", "x", "y", "name", "charges", "flashStyle", "flashTime", "flashColor", "channel", "mute", "module" }
    local guideTerms = {}
    for name, text in pairs({
        threat = "aggro agro threat bedrohung aggroeinstellungen", border = "border outline rahmen aggrorahmen",
        plates = "nameplates nameplate namensplaketten namensplakette plates", color = "color colour colors colours farbe farben",
        glow = "glow glows glowing highlight leuchten leuchtet hervorheben", flash = "flash flashes blink blinken aufblitzen",
        sound = "sound sounds ding beep audio noise hear audible ton toene hoeren akustisch piepen",
        voice = "speak say voice spoken tts announce vorlesen ansagen", party = "party gruppe gruppenrahmen", raid = "raid schlachtzug",
        percent = "percent percentage prozent", tooltip = "tooltip tooltips", preview = "preview vorschau",
        spell = "spell spells ability abilities skill skills zauber faehigkeit faehigkeiten",
        cd = "cd cds cdm cooldownmanager cooldown cooldowns abklingzeit abklingzeiten",
        ready = "ready usable available finishes finished ends expires over up bereit verfuegbar benutzbar ablaeuft endet fertig",
        pulse = "pulse pulses pulsing puls pulsieren aufpoppen aufploppen", middle = "middle center centre bildschirmmitte mitte screen bildschirm",
        combat = "combat kampf", size = "size groesse bigger smaller groesser kleiner", motion = "animation motion bewegung",
        hold = "duration hold dauer length", name = "name names namen spellname zaubername zaubernamen",
        charges = "charges charge count stacks ladungen aufladungen", style = "style stil",
        countdown = "countdown timer", x = "x horizontal horizontally", y = "y vertical vertically",
        position = "move position reposition verschieben platzieren",
    }) do
        for word in text:gmatch("%S+") do guideTerms[word] = name end
    end
    local guideFiller = KeySetFromWords [[
        what which we have all about available options features list there when if again back becomes become comes off
        manager both icon icons big pop pops popup alert alerts warn warning notify notification indication warnung benachrichtigung
        it s its let know tell give play goes pull pulled pulling get got has gains gain lose losing lost while
        happens after time runs out whenever something anything lights light hows trigger use
        appear appears large huge done just this only now useable who whom wer hat
        should possible function also any similar such
        bekommen kriege direkt erscheinen sehe soll zaubers grosses grossen grosse gross sind koennen lassen
        welche welchen was gibt es fuer alles wieder wenn sobald wird etwas ist meine kann benutzen nutzen mich
        benachrichtigen signal anzeigen symbol erscheint auf dem bildschirm abgelaufen bekomme habe
        ziehen ziehe erhalte verliere ertoent abspielen einen einer nur er sie
    ]]
    local function Resolve(text)
        if text == "spell override" or text == "override sound" or text == "spell replacement sound" then
            return { "replacement" }, "replacement", guideKeys.replacement
        end
        if text:find("minimap", 1, true) or text:find("minikarte", 1, true) or text:find("action", 1, true)
            or text:find("aktionsleiste", 1, true) then
            local subject = Data.RequestSubject(text)
            local list = subject == "minimap fonts" and fonts or subject == "action bar colors" and colors
            if list then return list, list[1], guideKeys[list[1]] end
        end
        if text == "omnicd" or text == "omni cd" or text == "group cooldowns" or text == "party cooldowns"
            or text == "gruppen cooldowns" or text == "gruppencooldowns" then
            return sharedList, "resurrection", guideKeys.resurrection
        end
        if not (text:find("agg", 1, true) or text:find("agro", 1, true) or text:find("threat", 1, true)
            or text:find("bedroh", 1, true) or text:find("cooldown", 1, true) or text:find("cd", 1, true)
            or text:find("abkling", 1, true) or text:find("ready", 1, true) or text:find("bereit", 1, true)
            or text:find("comes back", 1, true) or text:find("is back", 1, true) or text:find("faehigkeit", 1, true)
            or text:find("usable", 1, true) or text:find("available", 1, true) or text:find("verfuegbar", 1, true)) then return end
        local has = {}
        for word in text:gmatch("%S+") do
            local term = guideTerms[word]
            if term then has[term] = true
            elseif word == "pulls" and has.cd then has.pulse = true
            elseif not (requestFiller[word] or requestActions[word] or requestChanges[word] or guideFiller[word]) then return end
        end
        if has.cd and (text:find("off cooldown", 1, true) or text:find("off cd", 1, true)) then has.ready = true end
        if has.spell and (text:find("comes back", 1, true) or text:find("is back", 1, true)) then has.ready = true end
        if has.threat or text:find("aggrorahmen", 1, true) then
            if has.pulse or has.name or has.charges or has.position or has.countdown or has.style or has.x or has.y then return end
            if has.cd or has.spell or has.size or has.combat or has.motion or has.hold then return end
            if (has.party or has.raid) and (has.glow or has.flash or has.plates or has.sound) then return end
            if has.color and has.percent then return end
            local first = has.sound and "warning" or has.tooltip and "tooltip" or has.glow and (has.color and "glowColor" or "glow")
                or has.flash and "flash" or has.preview and "preview" or has.plates and (has.percent and "platePercent"
                    or has.color and (has.border and "plateBorder" or "tint") or "plates")
                or has.color and "color" or has.border and "border" or has.party and "party" or has.raid and "raid"
                or has.percent and "percent" or "border"
            return threatList, first, guideKeys[first]
        end
        if has.cd and has.countdown and not (has.party or has.raid or has.plates or has.color or has.size or has.spell
            or has.pulse or has.flash or has.glow or has.combat or has.sound or has.position or has.voice or has.ready) then
            return readyList, "countdown", guideKeys.countdown
        end
        if has.cd and (has.pulse or has.ready or has.middle or has.flash or has.sound or has.glow)
            or has.ready and (has.spell or has.pulse) then
            if has.flash and not (has.middle or has.pulse or has.plates or has.party or has.raid or has.tooltip or has.border) then
                local first = has.color and "flashColor" or has.hold and "flashTime" or has.style and "flashStyle" or "bling"
                return readyList, first, guideKeys[first]
            end
            if has.style or not has.pulse and (has.name or has.charges or has.x or has.y or has.position) then return end
            if has.color or has.border or has.plates or has.party or has.raid or has.tooltip then return end
            if not has.pulse and (has.size or has.combat or has.hold or has.motion) then return end
            local first = has.sound and "sound" or has.voice and "voice" or has.glow and "light" or has.motion and "motion"
                or has.pulse and (has.combat and "combat" or has.size and "size" or has.hold and "hold")
                or has.charges and "charges" or has.name and "name" or has.y and "y" or (has.x or has.position) and "x" or "pulse"
            return readyList, first, guideKeys[first]
        end
    end
    return Resolve
end

-- The editor and the menu can each be the first consumer.
local featureQuestion
function Data.FeatureQuestion(text)
    if not featureQuestion then featureQuestion = BuildFeatureQuestions() end
    return featureQuestion(text)
end
function Data.FeatureNames()
    if not featureQuestion then featureQuestion = BuildFeatureQuestions() end
    return Data.GuideNames
end

local conversational = KeySetFromWords [[
    turn switch off those lassen them
]]
function Data.RequestKeywords(text)
    text = text:gsub("^where s ", "where "):gsub("%f[%a]posishun%f[%A]", "position")
    text = text:gsub("open at the %a+ edge", "")
    local words, changed = {}, false
    for word in text:gmatch("%S+") do
        if requestFiller[word] or requestChanges[word] or conversational[word] then
            changed = true
        else
            words[#words + 1] = word
        end
    end
    if changed and #words >= 2 then return table.concat(words, " ") end
end

local requestTerms = {}
for meaning, words in pairs({
    fontsize = "schriftgroesse fontsize",
    health = "hp health healthbar leben lebenspunkte gesundheit lebensbalken lebensbalkens gesundheitsbalken",
    portrait = "portrait portraits portraet", name = "name names namen", cast = "cast casting castbar castbars zauberleiste zauberbalken",
    anchor = "side anchor seite anker", wrong = "wrong falsch falschen", spell = "spell zauber",
    columns = "columns column spalten spalte", shorten = "shorten truncate kuerzen abkuerzen",
    text = "text values numbers number zahlen zahl", decimals = "decimal decimals precision nachkommastellen dezimalstellen",
    missing = "missing invisible disappeared disappears verschwunden unsichtbar fehlt fehlen kein keine",
    own = "mine own personal eigene eigenen eigeneffekte", only = "only just nur",
    sort = "sort sorting order sortieren sortierung", duration = "duration remaining laufzeit dauer restzeit restdauer",
    texture = "texture textur", border = "border outline rand", thickness = "thickness dicke staerke",
    menu = "menu menus menue menues", font = "font typeface schriftart schrift", below = "below underneath unter unterhalb",
    tooltip = "tooltip tooltips", transparency = "transparent transparency opacity durchsichtig transparenz",
    actionbars = "actionbars hotbars aktionsleisten aktionsleiste", display = "lebensanzeige",
    minimap = "minimap minikarte", skin = "skin design",
    level = "level lvl stufe stufenzahl stufentext", deficit = "deficit defizit fehlendes fehlende",
    growth = "grow grows growth direction orientation alignment wachstum anordnen ausrichtung", horizontal = "horizontal horizontally sideways nebeneinander",
    vertical = "vertical vertically untereinander",
    party = "party partyframes gruppe gruppenrahmen gruppenmitglieder gruppenmitgliedern", raid = "raid raidframes raidrahmen schlachtzug",
    spacing = "spacing gap gaps abstand abstaende",
    width = "width breite wider breiter", height = "height hoehe",
    roles = "role roles rolle rollen rollensymbole", mapclock = "clock uhr uhrzeit", stack = "stack stacked stapeln",
    percent = "percentage percent prozent prozentzahl",
    mana = "mana power energy manabar powerbar energybar energieleiste energiebalken manaleiste manabalken ressourcenleiste",
    timer = "timer time times zauberzeit zeit", combat = "combat fighting kampf", clock = "kampfuhr kampftimer kampfzeit",
    res = "res rez resurrection", battle = "battle", brez = "brez bres battleres battlerez combatres combatrez kampfwiederbelebung",
    size = "bigger larger smaller size resize increase decrease tiny huge big small groesser kleiner groesse " ..
        "vergroessere vergroessern verkleinern klein winzig gross",
    buffs = "buff buffs staerkungszauber", debuffs = "debuff debuffs schwaechungszauber", icons = "icon icons symbole",
    class = "class klasse", color = "color colors colour colours farbe farben",
    classcolor = "classcolor classcolour classcolors classcolours klassenfarbe klassenfarben klassfarbe",
    bar = "bar bars balken leiste", both = "and und", frames = "unit unitframe unitframes",
    plates = "nameplate nameplates namensplakette namensplaketten",
    enemy = "enemy enemies feindliche feindlichen gegnerische gegnerischen gegner",
    friendly = "friendly freundliche freundlichen", neutral = "neutral neutrale neutralen",
}) do
    for word in words:gmatch("%S+") do requestTerms[word] = meaning end
end

local function DetailSubject(terms, count, scope, action, personal)
    if terms.cast then
        if terms.texture and count == (terms.bar and 3 or 2) then return "castbar texture" end
        if terms.width and count == (terms.bar and 3 or 2) then return scope .. " castbar width" end
        if terms.color and count == (terms.bar and 3 or 2) then return scope .. " castbar color" end
        local n = count - (terms.bar and 1 or 0) - (terms.timer and 1 or 0)
        if terms.icons and count == 2 + (terms.bar and 1 or 0) + (terms.spell and 1 or 0) + (terms.enemy and 1 or 0) then
            return (terms.enemy and "target" or scope) .. " cast icon"
        end
        if terms.decimals and n == 2 then return scope .. " cast time format" end
        if terms.timer and (action and n == 1 or terms.missing and n == 2) then return scope .. " cast time visibility" end
    end
    if terms.buffs or terms.debuffs then
        local lane = terms.buffs and "buffs" or "debuffs"
        if (terms.own and count == (terms.only and 3 or 2)) or (personal and count == 2) then
            return scope .. " own " .. lane
        end
        if terms.text and action and count == 2 then return scope .. " " .. lane .. " remaining time" end
        if terms.duration and count == (terms.timer and 3 or 2) then return scope .. " " .. lane .. " remaining time" end
        if terms.anchor and count == (terms.wrong and 3 or 2) then return scope .. " anchor " .. lane end
        if terms.sort and count == (terms.duration and 3 or 2) then return scope .. " sort " .. lane end
    end
end

-- Normalize a request inside the current editor. Keep unknown qualifiers
-- so a specific question never turns into a change to an unrelated switch.
local scopeWords = {
    orientation = "groupDirection", ausrichtung = "groupDirection",
    ["solo"] = "solo", ["alone"] = "solo", ["alleine"] = "solo", ["allein"] = "solo",
    ["aggro"] = "aggro", ["agro"] = "aggro", ["threat"] = "aggro", ["bedrohung"] = "aggro",
    ["border"] = "border", ["rahmenfarbe"] = "color", ["outline"] = "border",
    ["incoming"] = "incoming", ["incomingheals"] = "healing", ["heilprognose"] = "healing", ["eingehende"] = "incoming",
    ["heilung"] = "healing", ["heals"] = "healing", ["healing"] = "healing", ["prediction"] = "incoming", ["heal"] = "healing",
    ["range"] = "range", ["reichweite"] = "range", ["away"] = "range", ["entfernt"] = "range",
    ["wider"] = "width", ["breiter"] = "width", ["narrower"] = "width", ["schmaler"] = "width",
    ["taller"] = "height", ["hoeher"] = "height", ["font"] = "font", ["schrift"] = "font", ["schriftgroesse"] = "size",
}
local scopeNoise = KeySetFromWords [[
    member members between mitglieder mitgliedern group when if while m out too far weit ausserhalb players
    wie welche den meiner stelle stellen macht lassen anzeigen einblenden ausblenden
]]
local scopePhrases = {
    groupDirection = { "growth", "growth" }, spacing = { "spacing", "spacing" }, solo = { "while solo", "showSolo" },
    aggro = { "aggro border", "aggroOutlineMode" }, healing = { "heal prediction", "healPredEnabled" },
    range = { "out of range", "rangeFadeAlpha" }, width = { "width", "width" }, height = { "height", "height" },
    name = { "name", "showName" }, nameSize = { "name font size", "nameFontSize" }, short = { "shorten names", "nameMaxChars" },
    health = { "hp text", "showHPText" }, percent = { "hp value", "textCenter" },
    buffs = { "buffs", "auras.buff.enabled" }, debuffs = { "debuffs", "auras.debuff.enabled" },
}
local singleScopeTerms = { "groupDirection", "spacing", "solo", "range", "width", "height", "name", "buffs", "debuffs" }
local function ScopePhrase(has, count, action)
    if has.size and count == 1 then return "width" end
    if has.name and has.size and count == (has.font and 3 or 2) then return "nameSize" end
    if has.name and has.shorten and count == 2 then return "short" end
    if has.aggro and count == (has.border and 2 or 1) then return "aggro" end
    if has.healing and count == (has.incoming and 2 or 1) then return "healing" end
    if has.health then
        if (has.missing or has.deficit) and count == 2 then return "percent" end
        local n = count - (has.bar and 1 or 0) - (has.text and 1 or 0)
        if has.percent and n == 2 then return "percent" end
        if n == 1 and (has.text or action) then return "health" end
        if n ~= 2 or has.text then return end
        if has.width then return "width" end
        if has.height then return "height" end
    end
    if count ~= 1 then return end
    for _, key in ipairs(singleScopeTerms) do
        if has[key] then return key end
    end
end
function Data.EditorSubject(text, scope)
    local group = scope == "party" or scope == "raid" or scope == "mythicraid"
    local has, count, action = {}, 0, false
    for word in text:gmatch("%S+") do
        local term = scopeWords[word] or requestTerms[word]
        if requestActions[word] then action = true
        elseif term == scope or term == "raid" and scope == "mythicraid" or requestUnits[word] == scope then
            -- The list already supplies this context.
        elseif term then
            if not has[term] then has[term], count = true, count + 1 end
        elseif not (requestFiller[word] or requestChanges[word] or scopeNoise[word]) then return end
    end
    local key = ScopePhrase(has, count, action)
    local phrase = scopePhrases[key]
    if not phrase then return end
    if group then return phrase[1], "gf_" .. scope .. "." .. phrase[2] end
    if not requestUnits[scope] then return end
    if key == "width" or key == "height" then return "whole frame" end
    if key == "spacing" or key == "solo" or key == "range" or key == "groupDirection" then return end
    if key == "buffs" or key == "debuffs" then
        local unit = (scope == "boss" or scope == "arena") and (scope .. "1") or scope
        return phrase[1], "auras3.perUnit." .. unit .. ".layoutShared." .. (key == "buffs" and "showBuffs" or "showDebuffs")
    end
    local field = key == "health" and "showHP" or key == "short" and "shortenNames" or phrase[2]
    return phrase[1], scope .. "." .. field
end

local function GroupSubject(terms, count, action)
    if terms.party == terms.raid then return end
    local prefix = terms.party and "party " or "raid "
    if terms.spacing and count == 2 then return prefix .. "frame spacing" end
    if terms.growth and count == 2 then return prefix .. "frame growth" end
    if terms.roles and count == (terms.icons and 3 or 2) then return prefix .. "role visibility" end
    if terms.columns and count == 2 then return prefix .. "units per column" end
    if terms.name and terms.shorten and count == 3 then return prefix .. "shorten names" end
    if action and terms.name and count == 2 then return prefix .. "names visibility" end
    local n = count - (terms.text and 1 or 0) - (terms.bar and 1 or 0)
    if terms.health and (terms.percent or terms.deficit or terms.missing and action) and n == 3 then
        return prefix .. "health percentage"
    end
    if count == (terms.growth and 3 or 2) then
        if terms.horizontal then return prefix .. "horizontal growth" end
        if terms.vertical then return prefix .. "vertical growth" end
    end
end

function Data.RequestSubject(text)
    -- Questions about an entire feature should rank its own name, without
    -- giving "settings" or "have" a vote in unrelated descriptions.
    local topic = text:match("^what (.+) settings do we have$") or text:match("^what (.+) settings are there$")
        or text:match("^what (.+) settings$") or text:match("^which (.+) options are available$")
        or text:match("^welche (.+) einstellungen gibt es$") or text:match("^welche (.+) optionen habe ich$")
    if topic then return topic end
    local unit, action, change, count, terms = nil, false, false, 0, {}
    if text:find("target", 1, true) or text:find("ziel", 1, true) then
        text = text:gsub("anzeige vom ziel", "ziel")
        text = text:gsub("target of target", "targettarget"):gsub("ziel des ziels", "targettarget")
        text = text:gsub("ziel meines ziels", "targettarget")
        text = text:gsub("focus target", "focustarget"):gsub("pet target", "pettarget")
        text = text:gsub("zielzauberleiste", "ziel zauberleiste")
    end
    if text:find("time left", 1, true) then text = text:gsub("time left", "time") end
    if text:find("numbers", 1, true) then text = text:gsub("little numbers", "numbers") end
    if text:find("action bar", 1, true) then text = text:gsub("action bars?%f[%A]", "actionbars") end
    if text:find("spielernamen", 1, true) then text = text:gsub("%f[%a]spielernamen%f[%A]", "spieler namen") end
    if text:find("zauber", 1, true) then
        text = text:gsub("zauberbalkens%f[%A]", "zauberbalken"):gsub("zauberleiste[n]?%f[%A]", "zauberleiste")
    end
    text = text:gsub("combat rest timer", "combat res timer")
    if text:find("groups of ", 1, true) then
        text = text:gsub("groups of five%f[%A]", "columns"):gsub("groups of %d+", "columns")
    end
    if text:find("screen", 1, true) then
        text = text:gsub("taking up half the screen", "huge"):gsub("taking up the whole screen", "huge")
    end
    for word in text:gmatch("%S+") do
        local scope, term = requestUnits[word], requestTerms[word]
        if scope then
            if unit then return end
            unit = scope
        elseif term then
            if not terms[term] then terms[term], count = true, count + 1 end
        elseif requestActions[word] then action = true
        elseif requestChanges[word] then change = true
        elseif not requestFiller[word] and word ~= "when" and word ~= "ueber"
            and word ~= "between" and word ~= "members" and word ~= "zwischen" and word ~= "mitgliedern" then return end
    end
    if count == 2 and not unit then
        if terms.font and terms.menu then return "menu font" end
        if terms.font and terms.minimap then return "minimap fonts" end
        if terms.actionbars and terms.color then return "action bar colors" end
        if terms.border and terms.thickness then return "frame border thickness" end
        if terms.skin and terms.minimap then return "minimap appearance" end
        if terms.minimap and terms.size then return "minimap dimensions" end
        if terms.minimap and terms.mapclock then return "minimap clock visibility" end
        if terms.tooltip and terms.combat then return "unit tooltip combat" end
        if terms.enemy and (terms.spell or terms.cast) and action then return "enemy cast visibility" end
        if terms.tooltip and terms.color then return "tooltip border color" end
    end
    if not unit and count == 1 and terms.fontsize then return "shared frame font size" end
    if unit == "boss" and (terms.horizontal or terms.vertical) and count == ((terms.stack or terms.growth) and 2 or 1) then
        return "boss frame layout mode"
    end
    if unit and action and count == 0 then
        return "show " .. unit .. " frame"
    end
    if not unit and (terms.brez and count == (terms.timer and 2 or 1)
        or terms.res and (terms.battle or terms.combat) and count == (terms.timer and 3 or 2)) then
        return "battle res timer"
    end
    if not unit and (terms.clock and count == 1 or terms.combat and terms.timer and count == 2) then
        return "show combat timer"
    end
    if not unit and count == 2 and (terms.party or terms.raid) and (terms.width or terms.height) then
        return (terms.party and "party" or "raid") .. (terms.width and " frame width" or " frame height")
    end
    if not unit and change and terms.buffs and terms.debuffs and count == (terms.both and 3 or 2) then
        return "configure buffs and debuffs"
    end
    if not unit and terms.plates and action and count == 2 then
        local group = terms.enemy and "enemy" or terms.friendly and "friendly" or terms.neutral and "neutral"
        if group then return "enable " .. group .. " nameplates" end
    end
    if not unit and (terms.party or terms.raid) then return GroupSubject(terms, count, action) end
    local scope = unit or "player"
    if terms.level and action and count == 1 then return scope .. " level visibility" end
    local personal = terms.only and (text:find("%f[%a]my [a-z]*buffs?%f[%A]") or text:find("%f[%a]mein[enr]* [a-z]*buffs?%f[%A]"))
    local detail = DetailSubject(terms, count, scope, action, personal)
    if detail then return detail end
    if action and terms.cast and count == (terms.bar and 2 or 1) then return scope .. " castbar visibility" end
    if action and terms.portrait and count == 1 then return scope .. " portrait visibility" end
    if unit and terms.color and count == 1 then return scope .. " frame color" end
    if unit and terms.transparency and count == 1 then return scope .. " frame transparency" end
    if terms.mana and terms.color and count == (terms.bar and 3 or 2) then return "power bar colors" end
    if terms.display and action and count == 1 then return scope .. " health numbers" end
    if terms.name and (terms.size or terms.fontsize) and count == (terms.text and 3 or 2) then return scope .. " name size" end
    if terms.health then
        local n = count - (terms.bar and 1 or 0) - (terms.text and 1 or 0)
        if terms.mana and terms.below and n == 3 then return scope .. " power below health" end
        if n == 2 and (terms.deficit or action and terms.missing and not terms.text) then return scope .. " health percentage" end
        if n == 1 and action and terms.text then return scope .. " health numbers" end
    end
    if terms.health and not terms.bar then
        local n = count - (terms.text and 1 or 0)
        if action and n == 1 or terms.text and terms.missing and n == (terms.combat and 3 or 2) then
            return scope .. " health numbers"
        end
    end
    if terms.mana and action and count == (terms.bar and 2 or 1) then return scope .. " mana bar visibility" end
    if terms.health and terms.percent and count == (terms.bar and 3 or 2) then return scope .. " health percentage" end
    if terms.size and (terms.buffs or terms.debuffs) and count == (terms.icons and 3 or 2) then
        return scope .. (terms.buffs and " buffs bigger" or " debuffs bigger")
    end
    local colors = terms.classcolor and 1 or terms.class and terms.color and 2
    if colors then
        if terms.plates and not unit and count == colors + 1 then return "nameplate class colors" end
        if count == colors and not unit then return "class color" end
        if count == colors and unit and (action or change) then return scope .. " health bar class color" end
        if terms.health and count == colors + (terms.bar and 2 or 1) then return scope .. " health bar class color" end
    elseif terms.frames and terms.color and change and count == 2 and not unit then
        return "unit frame colors"
    elseif terms.health and terms.color and change and count == (terms.bar and 3 or 2) and not unit then
        return "health bar color"
    end
end

-- Full compact phrases contain independent concepts, not interchangeable
-- synonyms. Keep the source aliases but parse these as separate AND clauses.
Data.QUERY_COMPOUNDS = {
    ["目标框体大小"] = "目标 框体 大小", ["目標框架大小"] = "目標 框架 大小",
    ["施法条颜色"] = "施法条 颜色", ["施法條顏色"] = "施法條 顏色",
    ["隐藏小队框体"] = "隐藏 小队 框体", ["隱藏小隊框架"] = "隱藏 隊伍 框架",
}

-- Words the menu shows only as an abbreviation. Typed, a word counts like its
-- abbreviation where a label shows it ("health text" finds "Show HP Text"),
-- not like a weaker alias. The lexicon folds both sides like typed text.
Data.QUERY_EQUIVALENTS = {
    health = "hp", gesundheit = "hp", leben = "hp", vie = "pv", salud = "hp", salute = "hp",
    ["saúde"] = "hp", ["здоровье"] = "hp", ["생명력"] = "hp",
}

AddLocalizedAlias("调大", "target size|width|height|scale")
AddLocalizedAlias("放大", "target size|width|height|scale")

-- Search prepares the source in its existing bounded slices. A direct table
-- reader may request it too. Preserve companion writes, including cold deletes.
local aliasJob, aliasesReady
local aliasOverrides = {}
function Data.EnsureQueryAliases(deadline)
    if aliasesReady then return true end
    local job = aliasJob
    if not job then
        job = {
            rows = Lines(aliasRows),
            values = {},
            sharedTerms = {},
            sharedLists = {},
            index = 1,
            nativeLang = 1,
        }
        aliasJob = job
    end
    if job.rows then
        for line in job.rows do
            AddAliasRow(job.values, line, job.sharedTerms, job.sharedLists)
            if deadline and debugprofilestop() >= deadline then return false end
        end
        job.rows = nil
    end
    while job.index <= preNativeAdditions do
        local index = job.index
        MergeAliasTerms(job.values, aliasAdditions[index], aliasAdditions[index + 1], job.sharedTerms, job.sharedLists)
        job.index = index + 2
        if deadline and debugprofilestop() >= deadline then return false end
    end
    while job.nativeLang <= #NATIVE_QUERY_WORDS do
        local language = NATIVE_QUERY_WORDS[job.nativeLang]
        for kind, words in pairs(language) do
            local terms = NATIVE_ALIAS_TERMS[kind]
            if terms then
                for word in words:gmatch("[^|]+") do
                    MergeAliasTerms(job.values, word, terms, job.sharedTerms, job.sharedLists)
                end
            end
        end
        job.nativeLang = job.nativeLang + 1
        if deadline and debugprofilestop() >= deadline then return false end
    end
    while job.index <= #aliasAdditions do
        local index = job.index
        MergeAliasTerms(job.values, aliasAdditions[index], aliasAdditions[index + 1], job.sharedTerms, job.sharedLists)
        job.index = index + 2
        if deadline and debugprofilestop() >= deadline then return false end
    end
    for key, value in pairs(job.values) do
        if not aliasOverrides[key] then rawset(Data.QUERY_ALIASES, key, value) end
    end
    aliasesReady = true
    aliasJob, aliasRows, aliasAdditions, aliasOverrides = nil, nil, nil, nil
    return true
end
Data.QUERY_ALIASES = setmetatable({}, {
    __index = function(dictionary, key)
        Data.EnsureQueryAliases()
        return rawget(dictionary, key)
    end,
    __newindex = function(dictionary, key, value)
        if aliasOverrides then aliasOverrides[key] = true end
        rawset(dictionary, key, value)
    end,
})
