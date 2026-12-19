"""Meter-based mesh and material helpers for the buildings collection."""
import bpy
import bmesh


def mat(name, hex_color, metallic=0, roughness=.8):
    material = bpy.data.materials.get(name)
    if material is not None:
        return material
    material = bpy.data.materials.new(name)
    rgb = bytes.fromhex(hex_color.lstrip('#'))
    rgba = tuple(v / 12.92 if v <= .04045 else ((v+.055)/1.055)**2.4
                 for v in (n/255 for n in rgb)) + (1,)
    material.diffuse_color = rgba
    material.use_nodes = True
    p = material.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value = rgba
    p.inputs['Metallic'].default_value = metallic
    p.inputs['Roughness'].default_value = roughness
    return material


class Batch:
    def __init__(self, name):
        self.name = name
        self.v, self.f, self.mi, self.materials = [], [], [], {}

    def _poly(self, indices, material):
        self.f.append(indices)
        self.mi.append(self.materials.setdefault(material, len(self.materials)))

    def face(self, vertices, material):
        start = len(self.v)
        self.v.extend(tuple(p) for p in vertices)
        self._poly(tuple(range(start, len(self.v))), material)

    def box(self, center, size, material):
        x,y,z = center
        a,b,c = (n*.5 for n in size)
        i = len(self.v)
        self.v.extend([(x-a,y-b,z-c),(x+a,y-b,z-c),(x+a,y+b,z-c),(x-a,y+b,z-c),
                       (x-a,y-b,z+c),(x+a,y-b,z+c),(x+a,y+b,z+c),(x-a,y+b,z+c)])
        for face in ((3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)):
            self._poly(tuple(i+j for j in face), material)

    def finish(self, origin=(0,0,0)):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata([tuple(v[j]-origin[j] for j in range(3)) for v in self.v], [], self.f)
        for m in self.materials:
            mesh.materials.append(m)
        mesh.polygons.foreach_set('material_index', self.mi)
        mesh.update()
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.location = origin
        return obj


def collider(name, center, size):
    batch = Batch(name)
    batch.box(center, size, mat('CollisionProxy', '#CC4488'))
    obj = batch.finish(center)
    obj.display_type = 'WIRE'
    return obj


def prepare(obj):
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    # Orient connected closed volumes; keep authored winding on open surface details.
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    remaining = set(bm.faces)
    while remaining:
        seed = remaining.pop()
        part, queue, closed = [seed], [seed], True
        while queue:
            for edge in queue.pop().edges:
                if not edge.is_manifold:
                    closed = False
                for f in edge.link_faces:
                    if f in remaining:
                        remaining.remove(f)
                        part.append(f)
                        queue.append(f)
        if closed:
            bmesh.ops.recalc_face_normals(bm, faces=part)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
