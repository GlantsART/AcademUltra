"""Per-address facade specs for the getaway corridor: from the Morskoy junction past Yarche, along
Tereshkovoy to Lavrentyeva and Rzhanova avenues (game.escape). Sources and the state of each address: see REFERENCES.md.

FRONTS maps the OSM way id of a building (the parent's 'osm', i.e. b['osm']) to a spec for
style.apply_front. Only fields that differ from OSM and from the archetype are set; levels and
colours that OSM already gives are left out. No imports: the codes repeat style.py and facade.gdshader.

Codes: style/end 0 plain, 1 panel, 3 ribbon, 14 brick masonry (S_MASONRY), 15 windows on a tile grid
(S_TILED); gf 0 normal, 1 shop. Code 6 is a blank tiled cube with no windows: not for houses with windows.
Confidence in comments: card = 2GIS address card (floors / wall material, no photo date);
photo = 2GIS or Yandex photo without a verified date; typical = chosen by archetype, no address proof.
Not here on purpose: Yarche itself (the game model), Morskoy, Pirogova, Lyapunova, Ilyicha, Tsvetnoy,
Pravdy, Detsky, Zhemchuzhnaya plots, and buildings with no evidence (kept as OSM gives them).
"""

FRONTS = {
    # Tereshkovoy 19, garage/trade block beside Yarche. 2 floors (OSM and card agree).
    # photo: light facade, no garage gates visible. Typical plain window grid.
    'w51696539': dict(main='#E7E2D6', style=0, end=0, f=(3.0, 3.2, 1.5, 1.5, 0.4)),

    # Tereshkovoy 21A, 2 floors, ochre render, small windows, pitched roof. photo, no date.
    # Ground floor is not a shop row in the photo.
    'w51716224': dict(main='#C9975E', style=0, end=0, gf=0, f=(3.2, 3.0, 1.2, 1.3, 0.3)),

    # Tereshkovoy 21B, 1 floor, gable front, grey-green horizontal cladding, four windows on the end.
    # OSM gabled: built as a gable roof (pitched.roof, gabled), not flat.
    'w1066008287': dict(main='#8E9C8C', roof='hip', style=0, end=0, gf=0, f=(3.2, 3.0, 1.3, 1.3, 0.3)),

    # Tereshkovoy, even side 18-28: brick-look render per photos geo-T28.jpg and facade-T20.jpg. Main beige-grey,
    # end walls and the first-floor band in red-brick (bands=2). Floors and brick: 2GIS card. Stalin archetype kept.
    # Balconies stay as generated.
    'w48666206': dict(main='#B3A48A', acc='#8E4A34', style=14, end=14, bands=2),   # 18
    'w48666205': dict(main='#B3A48A', acc='#8E4A34', style=14, end=14, bands=2),   # 20
    'w44691640': dict(main='#B3A48A', acc='#8E4A34', style=14, end=14, bands=2),   # 22
    'w44691636': dict(main='#B3A48A', acc='#8E4A34', style=14, end=14, bands=2),   # 24
    'w48666413': dict(main='#B3A48A', acc='#8E4A34', style=14, end=14, bands=2),   # 28
    'w44691635': dict(main='#B3A48A', acc='#8E4A34', style=14, end=14, bands=2),   # 26, 63 m from the path

    # Tereshkovoy 30, institute block with a tiled light facade and no shop row on the ground floor
    # (card: 4 floors; photo, no date). COMPOUND: parts 595 (12.8 m, tall) and 596 (3.8 m) share this id.
    # Apply to the tall part only and do not set levels here. Roof stays hip.
    'w172447151': dict(main='#E6DDCB', style=15, end=15),

    # Lavrentyeva 16 (former bank), 2 floors (card). Photo, no date: light grey wall; plain windows, not a ribbon.
    'w50075637': dict(main='#D9D9D6', style=0, end=0, gf=0, f=(3.4, 2.4, 1.2, 1.2, 0.3)),

    # Rzhanova 2, Institute of Semiconductor Physics: card says 5 floors, OSM 6 (the 6th row is a red-brick
    # tech band per photo). levels is NOT set; decide between 5 and 6 with the owner.
    # Light square tiles on the wall, light low plinth (photo, no date).
    'w49906052': dict(main='#E2DDD0', plinth='#D9D2C0', style=15, end=15),
}
