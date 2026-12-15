extends Resource
# One drink on the menu, as data (the table the whole bartender job reads; a new drink is one more entry in
# bar_data.gd, or a .tres of this resource). `needs` maps an ingredient to what the recipe asks of it:
#   coffee, water   -> {"min": f, "max": f}   fraction of the cup (1.0 = brim)
#   condensed       -> {"level": "little" | "medium" | "lots"}   how long it was poured (see bar_data.pour_level)
#   sugar, lemon    -> {"count": n}           spoons / halves
# Ice is not in the recipe: the customer asks for it (see bar_order.gd).
@export var id := ""
@export var display_name := ""
@export var short_name := ""            # how a customer says it: "cà phê sữa"
@export var needs := {}
# Missing one of these, or any liquid that is not in `needs`, makes it the wrong drink (poured away).
@export var core: PackedStringArray = []
# Pairs [a, b]: a must have gone in the cup before b ("condensed" before "coffee").
@export var order: Array = []
@export var stir := true
@export var steps := ""                 # one line for the recipe card
