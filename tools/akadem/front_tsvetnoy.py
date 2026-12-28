"""Address fronts for the first part of the route: start, Tsvetnoy proezd, Zhemchuzhnaya, Vesenny proezd.

FRONTS maps the OSM id of the parent building (b['osm'] = s['parent']['osm']) to a profile.
Only fields confirmed by OSM, 2GIS or dated photos are set; sources and gaps: see REFERENCES.md.
Colours are #RRGGBB, estimated from the photos.

Fields (see style.apply_front): main, acc, plinth (colours); arch, roof, f, style, end, gf (codes
as in style.py; 10 = S_BLANK, 11 = S_SHOP, 14 = S_MASONRY); levels (above-ground floors);
balcony_step (column step, 0 = no balconies).
Keys not listed keep the values from building_look. Plinth is the base band; acc colours
blank-panel short walls (ends).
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
