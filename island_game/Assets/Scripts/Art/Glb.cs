using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using UnityEngine;
using UnityEngine.Rendering;

namespace Heirloom.Art
{
    /// <summary>
    /// Reads the models that models.sh made with Blender. Only the build and the editor do: the finished game has the
    /// meshes baked in.
    /// </summary>
    public static class Glb
    {
        public static readonly string Folder = Path.GetFullPath("Glb");

        [Serializable] class File_ { public Accessor[] accessors; public View[] bufferViews; public Mesh_[] meshes; public Named[] materials; }
        [Serializable] class Accessor { public int bufferView, componentType, count; public string type; }
        [Serializable] class View { public int byteOffset, byteLength; }
        [Serializable] class Mesh_ { public Primitive[] primitives; }
        [Serializable] class Primitive { public Attributes attributes; public int indices, material; }
        [Serializable] class Attributes { public int POSITION, NORMAL, TEXCOORD_0, COLOR_0; }
        [Serializable] class Named { public string name; }

        public static IEnumerable<string> Names => Directory.GetFiles(Folder, "*.glb").Select(Path.GetFileNameWithoutExtension).OrderBy(n => n, StringComparer.Ordinal);

        public static Mesh Load(string name, out string[] materials)
        {
            var bytes = File.ReadAllBytes(Path.Combine(Folder, name + ".glb"));
            var length = BitConverter.ToInt32(bytes, 12);
            var file = JsonUtility.FromJson<File_>(Encoding.UTF8.GetString(bytes, 20, length));
            var data = 20 + length + 8;
            int Start(int accessor) => data + file.bufferViews[file.accessors[accessor].bufferView].byteOffset;

            var points = new List<Vector3>();
            var normals = new List<Vector3>();
            var places = new List<Vector2>();
            var colors = new List<Color>();
            var parts = new List<int[]>();
            var names = new List<string>();
            foreach (var p in file.meshes[0].primitives)
            {
                var from = points.Count;
                var n = file.accessors[p.attributes.POSITION].count;
                int a = Start(p.attributes.POSITION), b = Start(p.attributes.NORMAL), c = Start(p.attributes.TEXCOORD_0), d = Start(p.attributes.COLOR_0);
                float F(int at) => BitConverter.ToSingle(bytes, at);
                float S(int at) => BitConverter.ToUInt16(bytes, at) / 65535f;
                for (var i = 0; i < n; i++)
                {
                    // Unity looks along +z where glTF looks along -z, which also turns the triangles round.
                    points.Add(new Vector3(F(a + i * 12), F(a + i * 12 + 4), -F(a + i * 12 + 8)));
                    normals.Add(new Vector3(F(b + i * 12), F(b + i * 12 + 4), -F(b + i * 12 + 8)));
                    places.Add(new Vector2(F(c + i * 8), F(c + i * 8 + 4)));
                    colors.Add(new Color(S(d + i * 8), S(d + i * 8 + 2), S(d + i * 8 + 4), S(d + i * 8 + 6)));
                }
                var index = file.accessors[p.indices];
                var at0 = Start(p.indices);
                var t = new int[index.count];
                for (var i = 0; i < t.Length; i++) t[i] = from + (index.componentType == 5125 ? (int)BitConverter.ToUInt32(bytes, at0 + i * 4) : BitConverter.ToUInt16(bytes, at0 + i * 2));
                for (var i = 0; i < t.Length; i += 3) (t[i + 1], t[i + 2]) = (t[i + 2], t[i + 1]);
                parts.Add(t);
                names.Add(file.materials[p.material].name);
            }
            var mesh = new Mesh { name = name, indexFormat = points.Count > 65000 ? IndexFormat.UInt32 : IndexFormat.UInt16 };
            mesh.SetVertices(points);
            mesh.SetNormals(normals);
            mesh.SetUVs(0, places);
            mesh.SetColors(colors);
            mesh.subMeshCount = parts.Count;
            for (var i = 0; i < parts.Count; i++) mesh.SetTriangles(parts[i], i, false);
            mesh.RecalculateBounds();
            materials = names.ToArray();
            return mesh;
        }
    }
}
