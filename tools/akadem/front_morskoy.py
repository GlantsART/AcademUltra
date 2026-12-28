"""Front profiles for Morskoy prospect. Photos and sources: see REFERENCES.md.

build_akadem.py takes an entry by the parent OSM id: b['osm'] = 'w' + way id.
2GIS cards give a wall material, which is not a cladding: most houses here are smooth render (facade-M21.jpg),
so the panel and block outlines keep the style.py look (stalin: plain walls, pale bands). Entries that would
change nothing were removed. Brick is kept only where the OSM colour is red brick (#bc5d3e, #915244).
Floors: OSM and 2GIS agree; no levels are set here.

Codes: 0 plain, 14 brick masonry, 15 windows on a tile grid (S_TILED).
"""

FRONTS = {
    # 2GIS card: brick; red-brick colour in OSM. Cladding not confirmed by a photo.
    'w44691637': dict(style=14, end=14),  # Морской 4, 5 storeys, khrush look
    'w44691619': dict(style=14, end=14),  # Морской 8
    'w44691617': dict(style=14, end=14),  # Морской 16
    # Office, 4 storeys. Colour and cladding from the owner's photo review.
    'w45326577': dict(main='#E0DBCF', style=15, end=15),  # Морской 2
    # Shop, 2 storeys, OSM colour #D19A8E. Colour from the owner's photo review.
    'w44691591': dict(main='#A94A38', bands=0),  # Морской 22
}
