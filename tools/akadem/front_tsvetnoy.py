"""Address fronts for the first part of the route: start, Tsvetnoy proezd, Zhemchuzhnaya, Vesenny proezd.

FRONTS maps the OSM id of the parent building (b['osm'] = s['parent']['osm']) to a base profile, as committed.
The base profile sets the random layout (entrances, trees, props, yards) and the look before the late step.
LATE maps the same ids to the late profile: the front that is drawn. build_akadem applies it after the random
layout has run, so a late profile never moves trees or props of the rest of the city (see build_akadem.py, LATE).
Only fields confirmed by OSM, 2GIS or dated photos are set; sources and gaps: see REFERENCES.md.
Colours are #RRGGBB, estimated from the photos.

Fields (see style.apply_front and style.FRONT_KEYS): main, acc, plinth (colours); arch, roof, f, style, end, gf
(codes as in style.py; 10 = S_BLANK, 11 = S_SHOP, 14 = S_MASONRY); levels (above-ground floors); balcony_step
(column step, 0 = no balconies); gabled (bool, gable roof on the ring); pitch (roof slope, degrees); gable
(colour of the gable ends); edge_codes {edge: (style, acc, ends4)} for the outer ring (acc 1 = accent colour,
ends4 1 = four panels with windows at 0.39 of the end, see facade.gdshader); ent_edges {edge: (t, ...)}
entrances at fractions of an edge; bal {edge: [(u_m, (floor2, floor3, ...)), ...]} balconies at metres from
the edge start, variants 0 closed white, 1 glazed white, 2 wood, 3 open rails, 4 green rails, 5 dark brown
screen with dark glazing, -1 none. LATE bal_alt=v gives every third balcony of the house variant v (no rng).
LATE only: plate {'edge': i, 'u': m, 'y': m} puts the address plate on that edge at u metres, height y (the
standard plate goes where build_akadem picks it otherwise).
Edges are numbered as in the exported outer ring (akadem_proto.json, rings[0]).
Keys not listed keep the values from building_look. Plinth is the base band; acc colours blank-panel short
walls (ends).
"""

FRONTS = {
    # Tsvetnoy 11: warm yellow long walls, pink-red plinth; 4 floors in 2GIS and OSM
    'w44691770': dict(levels=4, main='#E8C873', plinth='#B9695A'),
    # Tsvetnoy 17: light green panels with a wine-red base; end colour not seen, left unchanged
    'w44691764': dict(levels=4, plinth='#7E2E3A'),
    # Tsvetnoy 23: red-brick end wall with white panel seams; long wall stays cream-yellow
    'w44691761': dict(levels=4, acc='#9E4330', plinth='#5A302A'),
    # Tsvetnoy 29: yellow walls (colour from the 07.2023 photo, yard view); arch unchanged
    'w44691758': dict(main='#E3BE45'),
    # Zhemchuzhnaya 30: red-terracotta end, graphite base
    'w48666369': dict(acc='#B2553F', plinth='#3B3E42'),
    # Zhemchuzhnaya 28: dusty salmon end, grey base
    'w135651990': dict(acc='#D6907C', plinth='#6F7478'),
    # Zhemchuzhnaya 32: pale yellow long walls, dark base band
    'w48666370': dict(main='#F1E0A2', plinth='#4A4C4F'),
    # Zhemchuzhnaya 26: warm ochre walls (07.2023 photo, yard view); the photo attribution is not fully clear
    'w135651989': dict(main='#CFAE68'),
    # Zhemchuzhnaya 32A: one-storey small shop, plain light walls and small windows (no glass storefront).
    # The photo-to-outline match is presumed, not checked.
    'w85728287': dict(levels=1, arch='shop', main='#E9DDB4', style=0, end=10, gf=0, f=(3.4, 3.0, 1.2, 1.1, 0.3)),
    # Vesenny 6: yellow panels, dark brown-red base
    'w44691757': dict(main='#F1D27F', plinth='#5E302B'),
}

LATE = {
    # Tsvetnoy 23 (photos 29.12.2026): cream long walls, red-brick ends in four panels, flat roof kept
    # (no roof seen). Entrances stay as generated (three yard doors). Ends: edges 0 and 2.
    'w44691761': dict(
        levels=4, main='#F2D18A', acc='#9E4330', plinth='#73332F', f=(2.84, 2.50, 1.53, 1.45, 0.90), bal_alt=5,
        edge_codes={0: (2, 1, 1), 2: (2, 1, 1), 1: (1, 0, 0), 3: (1, 0, 0)},
        bal={1: [(1.81, (2, 1, 3)), (8.22, (2, 1, 1)), (14.62, (1, 2, 1)), (21.02, (3, 1, 2)),
                 (33.82, (1, 3, 0)), (40.22, (0, 2, 1))]}),
    # Tsvetnoy 25 (photos 29.12.2026): blue end with the «25» plate on edge 1, low hipped roof (10 deg),
    # four yard entrances on the long yard wall (edge 2).
    'w44691760': dict(
        levels=4, roof='hip', gabled=False, pitch=10.0, plinth='#60282B', acc='#1F4C94',
        f=(2.90, 3.20, 1.45, 1.42, 0.90),
        plate={'edge': 1, 'u': 10.1, 'y': 3.0},   # «25» 0.73 m from the left corner of the blue end (u counts from the right end, edge 11.03 m), 2.15 m above the base
        edge_codes={1: (2, 1, 1), 3: (2, 0, 1), 0: (1, 0, 0), 2: (1, 0, 0)},
        ent_edges={2: (0.145, 0.381, 0.609, 0.856)},
        bal={0: [(2.43, (0, 3, 1)), (8.83, (3, 0, 2)), (12.03, (1, 3, 0)), (15.23, (2, 1, 3)),
                 (18.43, (3, 2, 0)), (21.63, (0, 1, 3)), (24.83, (1, 0, 2)), (28.03, (3, 1, 0)),
                 (31.23, (0, 3, 1)), (34.43, (2, 0, 3)), (37.63, (1, 2, 0)), (40.83, (3, 0, 1)),
                 (44.03, (0, 2, 3)), (50.43, (2, 1, 0)), (53.63, (1, 0, 3)), (56.83, (3, 3, 1)),
                 (60.02, (0, 1, 2)), (63.22, (2, 0, 3))],
             2: [(2.43, (0, 1, 3)), (18.43, (1, 3, 0)), (31.23, (3, 0, 1)), (37.63, (0, 3, 2)),
                 (44.03, (2, 1, 0)), (63.24, (1, 0, 3))]}),
    # Tsvetnoy 27 (photos 29.12.2026): dark green long walls, light green ends in four panels, gable roof
    # (ridge along the long axis, green gable), four entrances moved to edge 3 (OSM stair nodes).
    'w44691759': dict(
        levels=4, roof='hip', gabled=True, pitch=24.0, gable='#17563B',
        main='#60925F', acc='#8CC59A', plinth='#722C3A', f=(2.90, 2.43, 1.52, 1.45, 0.90),
        edge_codes={0: (2, 1, 1), 2: (2, 1, 1), 1: (1, 0, 0), 3: (1, 0, 0)},
        ent_edges={3: (0.093, 0.372, 0.629, 0.897)},
        bal={1: [(2.05, (1, 1, 2)), (5.25, (3, 1, 2)), (11.65, (2, 1, 1)), (18.05, (1, 2, 1)),
                 (30.86, (2, 1, 3)), (37.26, (1, 3, 1)), (43.65, (3, 1, 2)), (50.05, (1, 2, 1))],
             3: [(2.05, (1, 1, 2)), (14.85, (3, 2, 1)), (27.66, (2, 1, 1)), (32.52, (1, 2, 3)),
                 (40.45, (2, 1, 0)), (46.85, (1, 3, 1)), (53.25, (3, 1, 2))]}),
    # Tsvetnoy 29 (photos 29.12.2026): yellow long walls, wine-red ends in four panels, gable roof,
    # two yard entrances on edges 4 and 5 (OSM stair nodes).
    'w44691758': dict(
        levels=4, roof='hip', gabled=True, pitch=23.0, gable='#841F29',
        main='#F2C443', acc='#96394A', plinth='#89413C', f=(2.90, 2.70, 1.55, 1.45, 0.90),
        plate={'edge': 1, 'u': 24.3, 'y': 3.87},  # «29» between the balconies of the long wall (was half hidden)
        edge_codes={0: (2, 1, 1), 2: (2, 1, 1), 1: (1, 0, 0), 3: (1, 0, 0), 4: (1, 0, 0), 5: (1, 0, 0), 6: (1, 0, 0)},
        ent_edges={4: (0.114,), 5: (0.892,)},
        bal_alt=5,   # dark brown balconies: about every third one (variant 5), spread over the floors
        bal={1: [(1.35, (3, 0, 0)), (12.15, (1, 3, 2)), (17.55, (0, 3, 1)), (31.05, (2, 3, 0)),
                 (36.45, (3, 0, 1)), (47.25, (0, 2, 3))],
             4: [(5.1, (0, 3, 0)), (14.7, (1, 1, 3))],
             5: [(5.8, (2, 2, 2))]}),
    # Zhemchuzhnaya 32 (photos 29.12.2026): cream long walls, dark red ends, dark base. Entrances, roof and
    # balconies stay as generated, a third of them green (variant 4). Side stair (kind 6) on the long wall,
    # edge 3, platform centre at u 58.5 m from the start of the edge (3.3 m from the red end corner, 1.25 m
    # from the footway). Its door in the wall above the platform is an assumption: the photo shows it under
    # branches. The address plate moves from the corner (0.5 m from a balcony) to the gap at u 5.9 m.
    'w48666370': dict(main='#F0D9A1', acc='#943B2C', plinth='#41454C', stair_edges={3: 0.9293},
                      plate={'edge': 3, 'u': 5.9, 'y': 3.81}, bal_alt=4),
    # Vesenny 6 (photos 29.12.2026): yellow long walls, red-terracotta ends in four panels, gable roof,
    # four yard entrances (edges 2 and 3, OSM stair nodes).
    'w44691757': dict(
        levels=4, roof='hip', gabled=True, pitch=23.0, gable='#572135',
        main='#F1D27F', acc='#6E2A22', plinth='#542B30', f=(2.90, 2.72, 1.60, 1.45, 0.90),
        edge_codes={0: (2, 1, 1), 5: (2, 1, 1), 1: (1, 0, 0), 2: (1, 0, 0), 3: (1, 0, 0), 4: (1, 0, 0),
                    6: (1, 0, 0)},
        ent_edges={2: (0.163,), 3: (0.05, 0.455, 0.915)},
        plate={'edge': 0, 'u': 10.5, 'y': 2.3},   # «6» on the left corner of the visible end, first floor
        bal_alt=4,   # green balconies: about every third one (variant 4), spread over the floors
        bal={6: [(2.4, (0, 3, 0)), (8.8, (2, 0, 3)), (15.2, (3, 1, 0)), (21.6, (0, 3, 1)), (28.0, (1, 0, 3)),
                 (34.4, (3, 0, 2)), (40.8, (0, 2, 1)), (53.6, (1, 3, 0)), (60.0, (3, 0, 0))],
             3: [(15.7, (2, 3, 2))],
             2: [(5.4, (3, 0, 3)), (15.0, (0, 3, 0))]}),
}
