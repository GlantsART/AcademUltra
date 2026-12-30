"""Address profiles for Ильича street: Co.Mein (21), Ильича 1-23 and the shopping centre at Ильича 6.

Keys are OSM way ids, as in b['osm'] = s['parent']['osm']. Each spec goes through style.apply_front
after building_look. A composite gets it on its tall ground part only, so 'levels' is set only for
single-part buildings. Sources and the state of each address: see REFERENCES.md.

Not here: Морской, 40 / Ильича, 2 (w44691574) has no profile; its look comes from the OSM tags.
"""

# shader codes, must match style.py (S_MASONRY and the GF_* codes are used as ints)
S_PLAIN, S_PANEL, S_BLANK_PANEL, S_RIBBON = 0, 1, 2, 3
S_MASONRY, S_TILED = 14, 15  # S_MASONRY: ordinary brick; S_TILED: windows on a 0.3 m tile grid (facade.gdshader)
GF_NORMAL, GF_SHOP, GF_BLANK = 0, 1, 3

HOTEL_ANNEX = dict(main='#D8BB88', acc='#D8BB88', plinth='#776858',
                   style=S_MASONRY, end=S_MASONRY, gf=GF_BLANK, keep=True)

# Late profiles: applied after the random layout (build_akadem, late pass). FRONTS stay as committed, so the
# trees and props of the layout do not move. 'keep': the committed doors, balconies and props stay as they are.
ILYICH_21_BALCONIES = (-1, 0, 0, 0, 0, 0, 0, 0)  # Floors 3–9, above the bar
LATE = {
	# Ильича, 21: tiled tower and one-storey wing. The bar keeps the existing ground-floor wall.
	'w463274862': dict(levels=9, bands=-4, bal={7: [(2.14, ILYICH_21_BALCONIES), (5.14, ILYICH_21_BALCONIES)]},
	                  annex=dict(main='#BFB9A4', acc='#8E8C84', plinth='#77746B', style=S_PLAIN, end=S_PLAIN,
	                             bands=-5, f=(2.0, 2.45, 2.0, 1.3, 0.3))),
	# Ильича, 23: brick and a tall crown. In this profile RIBBON and PLAIN are wide loggia faces;
	# TILED and PANEL continue the loggias across the bevels. All loggias are glazed (the owner's request).
	# circle 2 (29.12.2026): the crown and the notch walls read as beige-brown brick, the main brick a little more orange
	'w44691750': dict(main='#B8623F', acc='#A8917D', plinth='#686568', style=S_MASONRY, end=S_MASONRY, bands=4,
	                  f=(2.79, 3.0, 1.8, 1.5, 1.0), keep=True,
	                  edge_codes={25: (S_PLAIN, 0, 0), 26: (S_PANEL, 0, 0),
	                              35: (S_TILED, 0, 0), 36: (S_RIBBON, 0, 0),
	                              37: (S_PANEL, 0, 0), 46: (S_PANEL, 0, 0), 47: (S_PLAIN, 0, 0)}),
	# Ильича, 10: seven upper rows above the 4.65 m belt, one axis on the brick ends (edges 1 and 3).
	# Ground glazing on the terrace comes from ilyicha_8_10.gd; the base facade here is brick.
	'w44691752': dict(main='#E0C18B', acc='#DFDAD0', plinth='#716457', style=S_MASONRY, end=S_MASONRY,
	                  bands=3, levels=7, f=(2.6, 5.14, 3.7, 1.52, 0.55), gf=GF_BLANK, keep=True),
	'w176437541': HOTEL_ANNEX,
	'w176437550': HOTEL_ANNEX,
	'w176437548': HOTEL_ANNEX,
}

FRONTS = {
	# Ильича 3, 7: five-storey panel houses under hipped roofs. OSM 5 (hipped), 2GIS 5 (panel).
	# Old floor height gave 4 floors.
	'w44691576': dict(levels=5),  # Ильича, 3
	'w44691575': dict(levels=5),  # Ильича, 7

	# Ильича 11, 15: five-storey panel houses, flat roof. OSM 5, 2GIS 5 (panel).
	# Ильича 11: 5 floors confirmed on the roof-repair photo of 30.06.2024; its facade is not carried to the row.
	'w44691655': dict(levels=5),  # Ильича, 15
	'w48666607': dict(levels=5),  # Ильича, 11

	# Ильича 1, 5, 9, 13, 17: nine storeys, brick from the 2GIS card only (1966-1968); no facade photo. OSM colour kept;
	# 'modern' stays for the floor grid. The old grid gave 8 floors.
	'w44691578': dict(style=S_MASONRY, end=S_MASONRY, levels=9),  # Ильича, 1
	'w44691579': dict(style=S_MASONRY, end=S_MASONRY, levels=9),  # Ильича, 5
	'w48666606': dict(style=S_MASONRY, end=S_MASONRY, levels=9),  # Ильича, 9
	'w44691654': dict(style=S_MASONRY, end=S_MASONRY, levels=9),  # Ильича, 13
	'w44691657': dict(style=S_MASONRY, end=S_MASONRY, levels=9),  # Ильича, 17

	# Ильича 19: OSM 4 floors (kept), 2GIS 5 (panel). Plain walls and plain ends: the blank panel end would turn white.
	'w44691746': dict(style=S_PLAIN, end=S_PLAIN, levels=4),  # Ильича, 19

	# Ильича 23: fifteen storeys, dark red brick. Plinth is dark grey stone (photo 18.09.2023).
	# The light vertical stripes of the photo are not modelled.
	'w44691750': dict(acc='#D8D2C6', plinth='#4B4B4E', style=S_MASONRY, end=S_MASONRY, levels=15),  # Ильича, 23

	# Co.Mein, Ильича 21: tower and one-storey wing (one OSM way). The spec goes to the tower only; the wing keeps its archetype look.
	# Light grey-beige tiles with dark joints (undated 2GIS photo; 2GIS card says brick). Windows stay; the tile grid is 0.3 m (S_TILED), the photo's 0.6 m is not modelled.
	# Balconies only in the end niche per photo, not modelled, so none on the long walls.
	# Ground floor stays plain (no GF_SHOP): the porch, sign and cellar stair of bar_set.gd sit there.
	# gf 1 on one 13 m wall is not from this spec: dress.py sets it on the edge with a shop sign (kept).
	'w463274862': dict(acc='#8F8A82', plinth='#4A4642', style=S_TILED, end=S_TILED, balcony_step=0),

	# Ильича 10, «Золотая долина» hotel: eight storeys, brick (2GIS). Long horizontal ribbon windows
	# (photo 05.10.2023). The institute arch ignores end walls, so the blank light end is not drawn.
	'w44691752': dict(main='#BFB196', style=S_RIBBON, levels=8),  # Ильича, 10

	# Ильича 8, Дом связи: two storeys, long low sand-coloured wing. Not a shop front; plain windows.
	# Floors and windows are typology: only the length and colour are from the photo (05.10.2023).
	'w44691753': dict(main='#E8D8B0', style=S_PLAIN, end=S_PLAIN, gf=GF_NORMAL, f=(3.6, 3.0, 1.6, 1.6, 0.6),
	                  levels=2),  # Ильича, 8

	# Ильича 4, ДК: one row of glazing under the eave (photo 05.10.2023). Its tall hall volume is not
	# in the data (one 3.8 m solid), so only the facade is changed.
	'w560994272': dict(main='#CBC3B0', style=S_RIBBON, gf=GF_NORMAL, f=(3.6, 3.0, 2.4, 1.5, 0.3)),  # Ильича, 4

	# Shopping centre, Ильича 6 (two storeys, 6.8 m). Ground floor is shop glazing (GF_SHOP), upper
	# floors ribbon (GF_SHOP+S_RIBBON) on the long glazed blocks; small shops get plain upper windows
	# (GF_SHOP+S_PLAIN). The per-edge shop signs from dress.py keep GF_SHOP.
	'w72016473': dict(main='#B4B7B9', style=S_RIBBON, gf=GF_SHOP, levels=2),  # Ильича, 6, long block
	'w72016475': dict(main='#B4B7B9', style=S_RIBBON, gf=GF_SHOP, levels=2),  # Ильича, 6 (largest block)
	'w44691769': dict(main='#B4B7B9', style=S_RIBBON, gf=GF_SHOP, levels=2),  # Ильича, 6 (institute arch, already ribbon)
	'w72016474': dict(style=S_PLAIN, gf=GF_SHOP, levels=2),  # Ильича, 6
	'w72016477': dict(style=S_PLAIN, gf=GF_SHOP, levels=2),  # Ильича, 6
	'w56009493': dict(style=S_PLAIN, gf=GF_SHOP, levels=2),  # Ильича, 6а
}
