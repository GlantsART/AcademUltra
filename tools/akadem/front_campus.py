"""Address profiles for the campus streets: Universitetsky -> Pirogova (dorm No. 4) -> back to Co.Mein.

Plain data, no imports. Keys are OSM parent ids ('w123'); build_akadem.py takes FRONTS by b['osm'] and
applies each spec with style.apply_front() after building_look, before wall_styles.

Fields (all optional): main, acc, plinth (#RRGGBB), arch, roof ('flat' / 'hip'), f, style, end, gf
(style.py codes: 0 plain, 1 panel, 14 S_MASONRY, 15 S_TILED), bands, balcony_step, levels (single bodies only).
Composite parents (several parts): the spec goes to the tall ground part only, levels are dropped.
Low dorm annexes are styled by style.key_look and get their street end and doors after game_layout.
Not listed on purpose: NSU manual buildings, towers, arches, old main building. SUNC (4, 4/3) and the campus
brick (4/1, 4/2, the new dormitory) take their look from style.OVERRIDES; LATE above adds balconies and walls.
Sources and gaps: see REFERENCES.md.
"""

# Generated main-block doors absent in the street photos. The southern portal of No. 5 stays.
DORM_FAKE_DOORS = ((-294.61, -499.74), (-279.74, -533.54), (-281.93, -607.77))

# Balcony chequer over floors 2-6 (variant 7 = balcony_7, black slab and dark rails; 3 is used elsewhere):
# column A on floors 2, 4, 6, column B on 3, 5
_CHEQ_A = (7, -1, 7, -1, 7)
_CHEQ_B = (-1, 7, -1, 7, -1)

FRONTS = {
    # Dormitory No. 4, Pirogova 8. Main part: 5 storeys, ochre-brown walls, dull ochre seams (photo 08.2025,
    # not white), hipped roof. Plain walls; open balconies with railings from the 2nd storey.
    'w463272138': dict(main='#AE5A40', acc='#7E4336', plinth='#8A675C', roof='hip', style=0, end=0, balcony_step=4),
    # Dormitory No. 5, Pirogova 14. Main part: 5 storeys, pale blue panels, white frames, low pitched metal roof
    # (photo 08.2025). Colours are estimates from the photo.
    'w463272129': dict(main='#BFD6DC', acc='#EEF1EF', plinth='#6F7C80', roof='hip', style=1, end=1),
    # Ski base, no address (OSM: 1 level, 4 m, flat roof, material brick). No photo: estimate.
    'w130632695': dict(main='#A65B45', acc='#CFC7B9', plinth='#6E665E', roof='flat', style=14, end=14),
    # Dormitory No. 6: base empty on purpose, so the random layout stays as it was. The late step below draws it.
    'w463272128': dict(),
}

# Late profiles of the dormitories (photos 29.12.2026). Each one drives the tall part of its outline only; the
# annex keeps its own look. Balcony lists: {edge: [(u, (floor 2, floor 3, floor 4, floor 5)), ...]} with the
# variant per floor (-1 none); 6 = balcony_6, the open one with rust screens (akadem_kit.gd).
LATE = {
    # SUNC canteen: dark ground floor, cream fascia above the ribbon windows, inset roof storey.
    'w42243965': dict(
        main='#D2CABC', acc='#5E4A40', plinth='#463A34', style=3, end=3, gf=3,
        bands=2, f=(2.98, 3.0, 2.4, 1.92, 0.3), keep=True,
        upper=dict(inset=4.5, height=2.8, main='#D2CABC', acc='#D2CABC', roof='flat',
                   style=0, end=0, gf=0, f=(2.25, 4.9, 2.5, 0.82, 0.0), bands=-7)),   # bands -7: dark glass (facade.gdshader)
    # RP-8: dark red brick behind the trees, no rows of windows.
    'w55480971': dict(
        main='#875043', acc='#875043', plinth='#603C34', roof='flat', top=4.8,
        style=14, end=14, gf=3, levels=1, keep=True),
    # the two low boxes beside RP-8 (TP-2U, TP-1U; circle 2 of the 29.12.2026 review): the same brick profile and
    # the same 4.8 m roof, so the row reads as one substation
    'w806884698': dict(
        main='#875043', acc='#875043', plinth='#603C34', roof='flat', top=4.8,
        style=14, end=14, gf=3, levels=1, keep=True),
    'w806884699': dict(
        main='#875043', acc='#875043', plinth='#603C34', roof='flat', top=4.8,
        style=14, end=14, gf=3, levels=1, keep=True),
    # No. 4: orange-red panels, ochre seams, dark inserts under the wide windows, cornice band, checker balconies.
    # Edge 7 is the long wall by the entrance (v = -8.2), edge 1 the far wing (v = -1.6). Edge u counts from the
    # edge start (edge 7 starts at the far end). Glass blocks and the entrance are the dorm4.gd kit (not here).
    'w463272138': dict(
        main='#BA5637', acc='#A8834F', plinth='#6E5045', roof='hip', style=1, end=1, bands=-2,
        f=(2.92, 2.58, 1.1, 1.45, 0.9), ent_edges={},
        pipes=[(-295.89, -509.91, 18.7), (-300.91, -502.45, 18.7), (-305.93, -494.99, 18.7),
               (-290.16, -530.15, 18.7), (-284.58, -538.44, 18.7), (-280.12, -545.07, 18.7)],
        # edges 3 and 5 (the two walls facing north-east and south-east) are not in the photos: the same
        # chequer as edge 7, by bay index from the edge start (estimate)
        bal={7: [(24.6, (-1, 6, -1, 6)), (14.28, (-1, 6, -1, 6)), (22.0, (-1, -1, 6, -1)),
                 (11.7, (-1, -1, 6, -1)), (3.96, (-1, 6, -1, 6)), (1.38, (-1, -1, 6, -1))],
             1: [(1.43, (-1, 6, 6, 6))],
             3: [(0.1 + (k + 0.5) * 2.58, (-1, 6, -1, 6) if k % 2 == 0 else (-1, -1, 6, -1)) for k in range(14)],
             5: [(0.1 + (k + 0.5) * 2.58, (-1, -1, 6, -1) if k % 2 == 0 else (-1, 6, -1, 6)) for k in range(14)]}),
    # No. 5: blue-green panels, green-grey seams, two window widths, main portal on the Pirogova side (edge 7,
    # t 0.46 = (-305.8, -583.3)), no balconies, five roof pipes (ridge at about 1.2 m above the eave).
    'w463272129': dict(
        main='#8CC0CA', acc='#A9C3C0', plinth='#727E86', roof='hip', pitch=12.0, style=1, end=1, bands=-1,
        f=(2.92, 2.68, 1.15, 1.45, 0.9),
        ent_edges={7: (0.46,)}, ent_kind=7,
        pipes=[(-289.53, -596.63, 17.1), (-292.33, -592.49, 17.1), (-298.49, -583.37, 17.1),
               (-304.09, -575.08, 17.1), (-306.89, -570.94, 17.1)]),
    # No. 6: green panels, white seams and white inserts, green ends. Roof and entrance not seen: none drawn.
    'w463272128': dict(
        main='#85AA72', acc='#D8DCDA', plinth='#727E86', roof='hip', style=1, end=1, bands=-3,
        f=(2.92, 2.68, 1.15, 1.45, 0.9), ent_edges={}),
    # No. 4/1: black balconies in a chequer on the two west ends (balcony_3, dark rails; slab stays concrete),
    # gf 5 on edge 5 = the tall dark glass zone of the wing (facade.gdshader, dorm == 4). Edges count from v0.
    # plate «4/1» 0.7 m from the corner v3 (edge 3 starts at v3). The brick windows reserve each row, so the
    # plate sits in the gap between the first and second rows: 3.07..3.62 m, plate 0.45 m high
    'w1071823874': dict(bal={13: [(10.43, _CHEQ_A), (7.63, _CHEQ_B)], 2: [(7.4, _CHEQ_A), (10.2, _CHEQ_B)]},
                        gf_edges={5: 5}, plate={'edge': 3, 'u': 0.7, 'y': 3.345, 'h': 0.45}),
    # No. 4/2: the same balconies on the west end (edge 10) and the north end (edge 17).
    'w1071823875': dict(bal={10: [(8.35, _CHEQ_A), (2.75, _CHEQ_B)], 17: [(8.35, _CHEQ_A), (2.75, _CHEQ_B)]}),
    # No. 4/3 (leisure centre): the new look (style.OVERRIDES: three storeys, dark base 3.0 m) is drawn by the late
    # pass. Doors and props stay as generated, so the random layout does not move.
    'w1071823876': dict(keep=True),
}
