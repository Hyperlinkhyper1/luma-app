using System;
using System.IO;
using System.Linq;
using Heirloom.Art;
using Heirloom.Game;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace Heirloom.EditorTools
{
    /// <summary>Draws models next to each other: -names a,b,c or -people. The picture lands in Shots.</summary>
    public static class Sheet
    {
        public static string Argument(string name, string otherwise = null)
        {
            var args = Environment.GetCommandLineArgs();
            var i = Array.IndexOf(args, name);
            return i >= 0 && i + 1 < args.Length ? args[i + 1] : otherwise;
        }

        public static void Run()
        {
            Setup.Ensure();
            Library.Forget();
            QualitySettings.skinWeights = SkinWeights.FourBones;
            foreach (var set in Argument("-sets").Split(';'))
            {
                var name = set.Split('=')[0];
                if (name == "maps") { Maps(); continue; }
                EditorSceneManager.NewScene(NewSceneSetup.EmptyScene);
                Mood.Day(new GameObject("Sun").AddComponent<Light>());
                Shader.SetGlobalVector("_HPlayer", Vector4.zero);
                if (name == "people") People();
                else if (name == "talk") Talks();
                else if (name == "gait") Gaits();
                else if (name.StartsWith("strip")) Strip(name.EndsWith("run"));
                else if (name.StartsWith("face")) Close(name.EndsWith("2"));
                else if (name == "textures") Swatches(set.Split('=')[1].Split(','));
                else Line(set.Split('=')[1].Split(','));
                Shoot("Shots/" + name + ".png", name == "people" ? 14 : name == "gait" ? 6 : name.StartsWith("strip") ? 24 : name.StartsWith("face") ? 6 : name == "talk" ? 26 : 33);
            }
        }

        static void Maps()
        {
            const int one = 400;
            var all = Heirloom.World.IslandShape.All;
            var sheet = new Texture2D(one * 3, one * 2, TextureFormat.RGB24, false);
            for (var i = 0; i < all.Length; i++)
            {
                var map = all[i].Map(one).GetPixels();
                for (var k = 0; k < map.Length; k++) map[k] = Color.Lerp(Blob.Hex("#fdf6e3"), map[k], map[k].a);
                sheet.SetPixels(i % 3 * one, (1 - i / 3) * one, one, one, map);
                Debug.Log("SHOT " + all[i].id + " plants " + string.Join(", ", Heirloom.World.Growth.Plant(all[i]).GroupBy(g => g.kind).Select(g => g.Key + " " + g.Count())));
            }
            Directory.CreateDirectory("Shots");
            File.WriteAllBytes("Shots/maps.png", sheet.EncodeToPNG());
        }

        static Bounds All()
        {
            var all = UnityEngine.Object.FindObjectsByType<Renderer>(FindObjectsSortMode.None).Where(r => r.name != "Floor").ToArray();
            var b = all[0].bounds;
            foreach (var r in all) b.Encapsulate(r.bounds);
            return b;
        }

        static void Line(string[] names)
        {
            var watch = System.Diagnostics.Stopwatch.StartNew();
            var x = 0f;
            var z = 0f;
            var deep = 0f;
            var perRow = Mathf.CeilToInt(Mathf.Sqrt(names.Length * 1.5f));
            for (var i = 0; i < names.Length; i++)
            {
                if (i % perRow == 0 && i > 0) { z -= deep + .5f; x = 0; deep = 0; }
                var made = Library.Spawn(names[i], turn: names[i] is "limo" or "seaplane" ? 145 : 0);
                var b = made.GetComponent<Renderer>().bounds;
                made.transform.position += new Vector3(x - b.min.x, -Mathf.Min(0, b.min.y), z - b.max.z);
                x += b.size.x + .35f;
                deep = Mathf.Max(deep, b.size.z);
                var mesh = made.GetComponent<MeshFilter>().sharedMesh;
                Debug.Log($"SHOT model {names[i]} {mesh.triangles.Length / 3} triangles, {b.size.x:0.00} x {b.size.y:0.00} x {b.size.z:0.00}");
            }
            Debug.Log($"SHOT made in {watch.ElapsedMilliseconds} ms");
        }

        static void Swatches(string[] names)
        {
            for (var i = 0; i < names.Length; i++)
            {
                var q = GameObject.CreatePrimitive(PrimitiveType.Cube);
                q.transform.position = new Vector3(i % 6 * 1.1f, 0, -(i / 6) * 1.1f);
                q.transform.localScale = new Vector3(1, .05f, 1);
                var m = Materials.Make("matte", Color.white);
                m.SetTexture("_MainTex", Library.Texture(names[i]));
                m.SetFloat("_Scale", 1);
                q.GetComponent<Renderer>().sharedMaterial = m;
                var mesh = UnityEngine.Object.Instantiate(q.GetComponent<MeshFilter>().sharedMesh);
                mesh.colors = Enumerable.Repeat(Color.white, mesh.vertexCount).ToArray();
                q.GetComponent<MeshFilter>().sharedMesh = mesh;
            }
        }

        /// <summary>Four people from close by: every hairstyle in two pictures, and all the eyes.</summary>
        static void Close(bool second)
        {
            for (var i = 0; i < 4; i++)
            {
                var n = i + (second ? 4 : 0);
                var p = Puppet.Make(new Look { skin = n % 6, hair = n, hairColor = 1 + n % 5, eyes = i, eyeColor = 1 + n % 4, top = i, topColor = 1 + n, bottom = n % 2, bottomColor = 5, shoes = n % 3 });
                p.transform.position = new Vector3(i * .92f, 0, 0);
                p.transform.rotation = Quaternion.Euler(0, 180 + (i - 1.5f) * 8, 0);
                for (var s = 0; s < 30; s++) p.Step(.05f);
            }
        }

        /// <summary>Every gesture of a conversation, each with somebody who listens.</summary>
        static void Talks()
        {
            for (var i = 0; i < 9; i++)
            {
                var a = Puppet.Make(i % 3 == 0 ? Look.Notary : i % 3 == 1 ? Look.Driver : Look.Pilot);
                var b = Puppet.Make(Look.Random(i * 7 + 2));
                var at = new Vector3(i % 3 * 2.3f, 0, -(i / 3) * 1.9f);
                a.transform.SetPositionAndRotation(at + Vector3.right * .5f, Quaternion.Euler(0, 224, 0));
                b.transform.SetPositionAndRotation(at - Vector3.right * .5f, Quaternion.Euler(0, 136, 0));
                a.Talk.toward = b.transform;
                b.Talk.toward = a.transform;
                a.Talk.audience.Add(b.Talk);
                a.Act = Act.Talk;
                b.Act = Act.Listen;
                a.Speaking = true;
                a.Talk.Begin((Gesture)i);
                var said = i % 3 == 0 ? "a word or two." : i % 3 == 1 ? "is it so far?" : "look over there!";
                for (var s = 0; s < 14; s++) { a.Talk.Say(said[s % said.Length]); a.Step(.045f); b.Step(.045f); }
            }
        }

        /// <summary>One cycle from the side: walking above, running below. The last of each row carries an axe.</summary>
        static void Gaits()
        {
            for (var i = 0; i < 16; i++)
            {
                var run = i >= 8;
                var p = Puppet.Make(new Look { skin = 1, hair = 1, hairColor = 2, top = 1, topColor = 2, bottomColor = 4, shoes = 1 });
                p.transform.position = new Vector3(i % 8 * .95f, run ? 0 : 1.25f, 0);
                p.transform.rotation = Quaternion.Euler(0, i % 8 == 6 ? 180 : 100, 0);
                p.Speed = run ? Puppet.Running : Puppet.Walking;
                if (i % 8 == 7) { p.Carrying = true; Library.Spawn("axe", p.Hand).transform.localRotation = Quaternion.Euler(100, 0, 0); }
                var cycle = 2 / (run ? 5.6f : 4.6f);
                var time = cycle * 6 + cycle * (i % 8) / 8;
                for (var s = 0; s < 240; s++) p.Step(time / 240);
            }
        }

        /// <summary>A film of somebody who starts, goes on, turns a corner and stops, a fifteenth of a second between the pictures.</summary>
        static void Strip(bool run)
        {
            var fast = run ? Puppet.Running : Puppet.Walking;
            float low = 9, high = 0;
            for (var i = 0; i < 24; i++)
            {
                var p = Puppet.Make(new Look { skin = 1, hair = 1, hairColor = 2, top = 0, topColor = 2, bottomColor = 4, shoes = 1 });
                p.transform.position = new Vector3(i % 12 * .72f, 0, -(i / 12) * 1.5f);
                var speed = 0f;
                var yaw = 125f;
                for (var s = 0; s < 60 + i * 4; s++)
                {
                    var t = (s - 60) / 60f;
                    if (s < 60) { p.transform.rotation = Quaternion.Euler(0, yaw, 0); p.Step(1 / 60f); continue; }
                    speed = Mathf.MoveTowards(speed, t < 1.2f ? fast : 0, t < 1.2f ? 17 / 60f : 24 / 60f);
                    if (t > .75f) yaw = Mathf.LerpAngle(yaw, 215, 1 - Mathf.Exp(-14 / 60f));
                    p.transform.rotation = Quaternion.Euler(0, yaw, 0);
                    p.Speed = speed;
                    p.Step(1 / 60f);
                }
                if (i is > 5 and < 11) { low = Mathf.Min(low, p.Hat.position.y); high = Mathf.Max(high, p.Hat.position.y); }
            }
            Debug.Log($"SHOT the head goes up and down {(high - low) * 100:0.0} cm");
        }

        static void People()
        {
            for (var i = 0; i < 12; i++)
            {
                var look = i == 0 ? Look.Notary : i == 1 ? Look.Driver : i == 2 ? Look.Pilot : Look.Random(i * 31);
                if (i > 2) look.hair = (i - 3) % Look.HairStyles;
                if (i > 2) look.top = i % Look.Tops.Length;
                var p = Puppet.Make(look);
                p.transform.position = new Vector3(i % 6 * .95f + i / 6 * .45f, 0, -(i / 6) * 1.7f);
                p.transform.rotation = Quaternion.Euler(0, 180 + (i % 6 - 2.5f) * 14, 0);
                p.Act = (Act)(i % 12);
                if (i % 4 == 1) p.Gaze = Eyes.Happy;
                if (i % 5 == 4) p.Rest = Mouth.Grin;
                for (var s = 0; s < 40; s++) p.Step(p.Act is Act.Chop or Act.Strike or Act.Grab ? .008f : .05f);
            }
        }

        public static void Shoot(string path, float pitch = 33)
        {
            var b = All();
            var floor = GameObject.CreatePrimitive(PrimitiveType.Plane);
            floor.name = "Floor";
            floor.transform.position = new Vector3(b.center.x, 0, b.center.z);
            floor.transform.localScale = Vector3.one * 20;
            var fm = UnityEngine.Object.Instantiate(floor.GetComponent<MeshFilter>().sharedMesh);
            fm.colors = Enumerable.Repeat(Color.white, fm.vertexCount).ToArray();
            floor.GetComponent<MeshFilter>().sharedMesh = fm;
            floor.GetComponent<Renderer>().sharedMaterial = Materials.Make("plaster", Blob.Hex("#b9d6a2"));
            var cam = new GameObject("Camera").AddComponent<Camera>();
            cam.fieldOfView = 24;
            cam.clearFlags = CameraClearFlags.SolidColor;
            cam.backgroundColor = Blob.Hex("#bfe6f2");
            cam.farClipPlane = 500;
            cam.allowMSAA = true;
            var turn = Quaternion.Euler(pitch, 0, 0);
            var w = b.size.x * .54f;
            var h = (b.size.z * Mathf.Sin(pitch * Mathf.Deg2Rad) + b.size.y * Mathf.Cos(pitch * Mathf.Deg2Rad)) * .56f;
            var need = Mathf.Max(h, w / (16f / 9)) / Mathf.Tan(12 * Mathf.Deg2Rad);
            cam.transform.SetPositionAndRotation(b.center - turn * Vector3.forward * (need + b.size.z * .3f), turn);
            Save(cam, path, 1600, 900);
        }

        public static void Save(Camera cam, string path, int width, int height)
        {
            var rt = new RenderTexture(width, height, 24, RenderTextureFormat.ARGB32, RenderTextureReadWrite.sRGB) { antiAliasing = 4 };
            cam.targetTexture = rt;
            cam.Render();
            cam.Render();
            RenderTexture.active = rt;
            var t = new Texture2D(width, height, TextureFormat.RGB24, false);
            t.ReadPixels(new Rect(0, 0, width, height), 0, 0);
            t.Apply();
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            File.WriteAllBytes(path, t.EncodeToPNG());
            Debug.Log("SHOT saved " + path);
        }
    }
}
