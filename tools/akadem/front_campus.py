"""Address profiles for the campus streets: Universitetsky -> Pirogova (dorm No. 4) -> back to Co.Mein.

Plain data, no imports. Keys are OSM parent ids ('w123'); build_akadem.py takes FRONTS by b['osm'] and
applies each spec with style.apply_front() after building_look, before wall_styles.

Fields (all optional): main, acc, plinth (#RRGGBB), arch, roof ('flat' / 'hip'), f, style, end, gf
(style.py codes: 0 plain, 1 panel, 14 S_MASONRY, 15 S_TILED), bands, balcony_step, levels (single bodies only).
Composite parents (several parts): the spec goes to the tall ground part only, levels are dropped.
Low dorm annexes are styled by style.key_look and get their street end and doors after game_layout.
Not listed on purpose: NSU manual buildings, towers, arches, old main building, SUNC, campus 4/1 and 4/2.
Sources and gaps: see REFERENCES.md.
"""

# Generated main-block doors absent in the street photos. The southern portal of No. 5 stays.
DORM_FAKE_DOORS = ((-294.61, -499.74), (-279.74, -533.54), (-281.93, -607.77))

FRONTS = {
    # Dormitory No. 4, Pirogova 8. Main part: 5 storeys, ochre-brown walls, dull ochre seams (photo 08.2025,
    # not white), hipped roof. Plain walls; open balconies with railings from the 2nd storey.
    'w463272138': dict(main='#AE5A40', acc='#7E4336', plinth='#8A675C', roof='hip', style=0, end=0, balcony_step=4),
    # Dormitory No. 5, Pirogova 14. Main part: 5 storeys, pale blue panels, white frames, low pitched metal roof
    # (photo 08.2025). Colours are estimates from the photo.
    'w463272129': dict(main='#BFD6DC', acc='#EEF1EF', plinth='#6F7C80', roof='hip', style=1, end=1),
    # Ski base, no address (OSM: 1 level, 4 m, flat roof, material brick). No photo: estimate.
    'w130632695': dict(main='#A65B45', acc='#CFC7B9', plinth='#6E665E', roof='flat', style=14, end=14),
}
