extends Resource
class_name CubeTypeData

##Metal and Gem Cubes are rolled by their perks; Plain is everything else (like Explosive Cubes)
enum Family { PLAIN, METAL, GEM }

@export var id: StringName
@export var display_name: String
@export var hp_mult: float = 1.0
@export var credit_mult: float = 1.0
@export var material: Material
@export var explodes: bool = false
@export var family: Family = Family.PLAIN
##how often this cube shows up before any upgrades (0.02 = 2%). The metals are set 4:3:2:1 from Copper down to
##Iridium (1.5% each step), and the gems 8:5:3:2:1 from Amethyst down to Diamond (0.2% each step)
@export var base_chance: float = 0.0
##Polishing: how many clicks it takes to polish this cube before clicks damage it (0 for cubes that can't be polished)
@export var polish_clicks: int = 0
