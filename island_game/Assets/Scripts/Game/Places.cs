using System.Collections.Generic;
using Heirloom.Art;
using Heirloom.World;
using UnityEngine;

namespace Heirloom.Game
{
    /// <summary>The places before the island. Each is seen from the front, so the wall on that side is left out.</summary>
    public static class Places
    {
        public static Stage Home(out Transform envelope)
        {
            var s = new Stage("Home") { distance = 10.6f, view = Rect.MinMaxRect(-1.1f, -1.1f, 1.1f, .8f) };
            s.Put("room", 0, 0, 0);
            s.Put("bed", -2.35f, 0, 1.25f);
            s.Put("nightstand", -1.4f, 0, 2.12f);
            s.Put("lamp", -1.4f, .53f, 2.12f, scale: 1.1f);
            s.Lamp(-1.4f, 1.15f, 1.9f, "#ffc987", 1.5f, 3.4f);
            s.Put("shelf", -2.4f, 1.5f, 2.34f);
            s.Put("picture", -2.45f, 2.15f, 2.46f);
            s.Put("radiator", -.45f, 0, 2.3f);
            s.Put("door", 1.15f, 0, 2.5f);
            s.Put("fridge", 2.68f, 0, 2.05f);
            s.Put("clock", 2.1f, 2.05f, 2.46f);
            s.Put("stove", 2.7f, 0, 1.1f, 90);
            s.Put("kettle", 2.78f, .86f, 1.25f, 30);
            s.Put("table", 1.75f, 0, -.75f);
            s.Put("chair", .95f, 0, -.7f, -90);
            s.Put("rug", -1.95f, 0, -1.75f);
            s.Put("box", 2.7f, 0, -1.9f, 8);
            s.Put("box", 2.75f, .42f, -1.88f, -14, .72f);
            s.Put("box", -2.75f, 0, -1.7f, 82);
            s.Put("tv", -2.72f, .42f, -1.68f, -62);
            s.Put("bucket", .15f, 0, .95f);
            s.Put("pot_plant", -.45f, .98f, 2.42f, scale: .55f);
            s.Put("window_view", -.6f, .22f, 2.67f);
            envelope = s.Put("envelope", 1.15f, 0, 2.75f, -12, 1.35f).transform;

            var f = s.field;
            f.canStand = p => Mathf.Abs(p.x) < 2.86f && p.y is > -2.2f and < 2.2f;
            f.Box(-2.35f, 1.25f, .66f, 1.12f);
            f.Box(-1.4f, 2.12f, .3f, .28f);
            f.Box(-.45f, 2.3f, .5f, .12f);
            f.Box(2.68f, 2.05f, .36f, .38f);
            f.Box(2.7f, 1.1f, .38f, .4f);
            f.Round(new Vector2(1.75f, -.75f), .56f);
            f.Round(new Vector2(.95f, -.7f), .24f);
            f.Box(2.7f, -1.9f, .3f, .27f);
            f.Box(-2.74f, -1.68f, .38f, .36f);
            f.Round(new Vector2(.15f, .95f), .15f);
            var drop = 0f;
            s.tick = dt =>
            {
                drop -= dt;
                if (drop > 0) return;
                drop = 1.7f;
                Burst.Make("bit_drop", new Vector3(.15f, .28f, .95f), 3, .9f, .35f, 7, .5f, .03f);
            };
            return s;
        }

        public static Stage Lobby()
        {
            var s = new Stage("Lobby") { distance = 12.4f, view = Rect.MinMaxRect(-2.5f, -1.5f, 2.9f, 1.4f) };
            s.Put("lobby_room", 0, 0, 0);
            s.Put("elevator", 0, 0, 3.62f);
            s.Put("carpet", 0, 0, .35f);
            s.Put("glass_door", 5.25f, 0, -1.2f, 90);
            s.Put("desk", -3f, 0, 2.05f);
            s.Put("letterboxes", 2.8f, 1.15f, 3.5f);
            s.Put("sofa", -4.55f, 0, -.9f, -90);
            s.Put("pot_plant", -4.7f, 0, .95f, 40, 1.55f);
            s.Put("pot_plant", 4.65f, 0, 3.05f, 120, 1.7f);
            s.Put("pot_plant", 4.7f, 0, .55f, 200, 1.35f);
            s.Put("picture", -3f, 2.2f, 3.55f, scale: 1.8f);
            s.Put("wall_lamp", -1.25f, 1.9f, 3.56f, scale: 1.3f);
            s.Put("wall_lamp", 1.25f, 1.9f, 3.56f, scale: 1.3f);
            s.Put("wall_lamp", 4.5f, 1.9f, 3.56f, scale: 1.3f);
            s.Lamp(-1.25f, 2.2f, 2.9f, "#ffcf92", .95f, 4.2f);
            s.Lamp(1.25f, 2.2f, 2.9f, "#ffcf92", .95f, 4.2f);
            s.Lamp(4.3f, 2.2f, 2.8f, "#ffcf92", .8f, 3.6f);
            s.Put("suitcase", 2.55f, 0, .95f, 24);
            s.steps = p => Mathf.Abs(p.x) < .8f ? "step_grass" : "step_stone";
            var f = s.field;
            f.canStand = p => Mathf.Abs(p.x) < 4.95f && p.y is > -3.2f and < 3.3f;
            f.Box(-3f, 2.05f, 1.2f, .42f);
            f.Box(-4.55f, -.9f, .45f, 1f);
            f.Round(new Vector2(-4.7f, .95f), .3f);
            f.Round(new Vector2(4.65f, 3.05f), .32f);
            f.Round(new Vector2(4.7f, .55f), .28f);
            f.Box(2.55f, .95f, .32f, .16f, 24);
            return s;
        }

        static readonly string[] Houses = { "house_a", "house_c", "house_b", "house_d", "house_b", "house_a", "house_d", "house_c" };

        static void Block(Stage s, float from, int houses, bool people)
        {
            for (var i = 0; i < houses; i++)
            {
                var x = from + i * 6.25f;
                s.Put(Houses[((i % 8) + 8) % 8], x, 0, 6.15f);
                if (i % 2 == 0 && !(people && Mathf.Abs(x) < 1)) s.Put("lamppost", x + 3.1f, .14f, .25f);
                if (i % 4 == 1) s.Put("planter", x - 1.4f, .14f, 2.55f);
                if (i % 4 == 2) s.Put("bench", x - 1.3f, .14f, 2.5f);
                if (i % 4 == 3) s.Put("oak_c", x + 1.2f, .1f, .55f, i * 70, .82f);
                if (i % 8 == 5) s.Put("hydrant", x + .4f, .14f, .35f);
            }
        }

        public static Stage Street(out Transform limo)
        {
            var s = new Stage("Street") { distance = 13.4f, view = Rect.MinMaxRect(-6, -.3f, 9, 1.4f) };
            Block(s, -25, 9, true);
            foreach (var x in new[] { -20, 0, 20 })
            {
                s.Put("sidewalk", x, 0, 1.55f);
                s.Put("road", x, 0, -2.7f);
                s.Put("sidewalk", x, 0, -6.95f, 180);
            }
            for (var i = 0; i < 6; i++) s.Put(i % 2 == 0 ? "planter" : "bench", -16 + i * 6.5f, .14f, -6.9f, 180);
            limo = Limo(s, 4.2f, -1.3f, 90);
            s.steps = _ => "step_stone";
            s.field.floor = _ => .14f;
            s.field.canStand = p => p.x is > -9 and < 12 && p.y is > .02f and < 2.95f;
            foreach (var (x, z, r) in new[] { (-3.15f, .25f, .16f), (9.35f, .25f, .16f), (-9.4f, .25f, .16f) }) s.field.Round(new Vector2(x, z), r);
            s.field.Box(-14.15f + 6.25f * 3.75f, 2.5f, .75f, .3f);
            s.field.Round(new Vector2(-5.05f, .55f), .26f);
            return s;
        }

        public static Transform Limo(Stage s, float x, float z, float turn)
        {
            var limo = s.Put("limo", x, 0, z, turn).transform;
            foreach (var wx in new[] { -.8f, .8f })
            foreach (var wz in new[] { -1.95f, 1.95f })
            {
                var w = Library.Spawn("wheel", limo, new Vector3(wx, .36f, wz));
                w.name = "Wheel";
            }
            return limo;
        }

        public static void Roll(Transform limo, float metres)
        {
            foreach (Transform t in limo) if (t.name == "Wheel") t.Rotate(metres / .36f * Mathf.Rad2Deg, 0, 0, Space.Self);
        }

        public const float Lap = 100;

        /// <summary>A stretch of town that repeats, so the drive can take as long as the conversation.</summary>
        public static Stage Drive(out Transform limo)
        {
            var s = new Stage("Drive");
            Block(s, -50, 32, false);
            for (var x = -50; x <= 150; x += 20)
            {
                s.Put("sidewalk", x, 0, 1.55f);
                s.Put("road", x, 0, -2.7f);
                s.Put("sidewalk", x, 0, -6.95f, 180);
            }
            for (var x = -50; x < 150; x += 10)
            {
                s.Put(x % 20 == 0 ? "oak_a" : "oak_b", x + 2, .1f, -7.2f, x * 37, .8f);
            }
            limo = Limo(s, 0, -1.7f, 90);
            return s;
        }

        /// <summary>Where the seaplane lies at the airport, with its wing clear of the quay.</summary>
        public static readonly Vector3 Mooring = new(1.6f, -1f, -14.8f);

        public static Stage Airport(out Transform plane)
        {
            var s = new Stage("Airport") { distance = 14.6f, view = Rect.MinMaxRect(-7, -4.6f, 6, 2.2f) };
            s.Put("apron", 0, 0, 0);
            s.Put("terminal", 0, 0, 9.4f);
            s.Put("tower", 11.4f, 0, 4);
            Mainland(s);
            IslandGround.Sea(s.root, -.8f, drift: new Vector2(.12f, .05f));
            plane = Plane(s.root);
            plane.localPosition = Mooring;
            plane.localRotation = Quaternion.Euler(0, -90, 0);
            s.Put("dock", 1.6f, -.42f, -9.2f);
            Limo(s, -9.6f, 2.6f, 60);
            s.Put("crate", 6.8f, 0, -2.6f, 12);
            s.Put("crate", 7.7f, 0, -2.4f, -8);
            s.Put("crate", 7.2f, .7f, -2.5f, 30);
            s.Put("barrel", 6.2f, 0, -1.7f);
            s.Put("suitcase", 5.4f, 0, 3.4f, -30);
            s.Put("windsock", 9.5f, 0, -4.4f, 20);
            for (var i = 0; i < 6; i++) if (i != 3) s.Put("bollard", -11 + i * 4.4f, 0, -5.55f);
            s.Put("planter", -3.4f, 0, 5.4f);
            s.Put("planter", 4.8f, 0, 5.4f);
            s.Put("bench", -5.6f, 0, 5.1f);
            s.steps = _ => "step_stone";
            var f = s.field;
            f.canStand = p => p.x is > -12.5f and < 12.5f && p.y is > -5.75f and < 5.9f;
            f.Box(-9.6f, 2.6f, .95f, 3.05f, 60);
            f.Box(7.2f, -2.5f, .95f, .45f);
            f.Round(new Vector2(11.4f, 4), 1.5f);
            f.Round(new Vector2(6.2f, -1.7f), .34f);
            f.Round(new Vector2(9.5f, -4.4f), .15f);
            f.Box(5.4f, 3.4f, .34f, .16f, -30);
            f.Box(-3.4f, 5.4f, .62f, .32f);
            f.Box(4.8f, 5.4f, .62f, .32f);
            f.Box(-5.6f, 5.1f, .78f, .34f);
            for (var i = 0; i < 6; i++) if (i != 3) f.Round(new Vector2(-11 + i * 4.4f, -5.55f), .17f);
            return s;
        }

        /// <summary>The town behind the airport: the shore on both sides, a road, houses, trees and the hills beyond.</summary>
        static void Mainland(Stage s)
        {
            float Coast(float x) => Mathf.Lerp(-3.5f, 3 * Mathf.Sin(x * .09f) + 1.5f * Mathf.Sin(x * .23f + 1) + Mathf.Abs(x) * .06f, Mathf.Clamp01((Mathf.Abs(x) - 14) / 10));
            float Height(Vector2 p)
            {
                var inland = p.y - Coast(p.x);
                var far = Mathf.Clamp01((p.y - 40) / 50);
                return Mathf.Lerp(-2.6f, -.06f, Mathf.SmoothStep(0, 1, (inland + 4) / 6)) + far * far * 7 * (1 + .5f * Mathf.Sin(p.x * .05f));
            }
            IslandGround.Land(s.root, Rect.MinMaxRect(-130, -14, 130, 110), 1.3f, Height, p => new Color(Mathf.Clamp01(1.6f - (p.y - Coast(p.x)) * .45f), 0, 0, 1));
            for (var x = -80; x <= 80; x += 20)
            {
                s.Put("road", x, -.03f, 18.4f);
                s.Put("sidewalk", x, -.05f, 22.5f);
            }
            for (var i = -12; i <= 12; i++) s.Put(Houses[(i + 16) % 8], i * 6.25f, 0, 27.2f);
            for (var i = -6; i <= 6; i++) s.Put("lamppost", i * 12 + 3, .08f, 21.3f);
            var r = new System.Random(8);
            string[] trees = { "oak_a", "oak_b", "oak_c", "pine_a", "oak_b" };
            for (var i = 0; i < 210; i++)
            {
                var p = new Vector2((float)r.NextDouble() * 200 - 100, (float)r.NextDouble() * 84);
                var size = .9f + (float)r.NextDouble() * .5f;
                var turn = (float)r.NextDouble() * 360;
                if (p.y - Coast(p.x) < 4 || Mathf.Abs(p.x) < 16 && p.y < 15.4f || p.y is > 14.6f and < 33) continue;
                s.Put(trees[i % 5], p.x, Height(p) - .05f, p.y, turn, p.y > 33 ? size * 1.5f : size);
            }
            for (var i = 0; i < 60; i++)
            {
                var x = (i % 2 == 0 ? -1 : 1) * (15.5f + (float)r.NextDouble() * 30);
                var p = new Vector2(x, Coast(x) + 3 + (float)r.NextDouble() * 9);
                s.Put(i % 4 == 0 ? "bush_a" : i % 4 == 1 ? "flower_a" : i % 4 == 2 ? "tuft" : "flower_c", p.x, Height(p), p.y, i * 50);
            }
            foreach (var (x, z, turn) in new[] { (-34f, -30f, 70f), (30f, -44f, 110f), (52f, -24f, 250f) }) s.Put("boat", x, -1.05f, z, turn);
        }

        /// <summary>Water that is thrown up behind the floats, and the foam it leaves.</summary>
        public static void Spray(Vector3 at, float strength = 1)
        {
            Burst.Make("bit_drop", at + Vector3.up * .15f, 9, 3.1f * strength, .6f, 9, .75f, .5f);
            Burst.Make("bit_foam", at, 5, .8f, 1.5f, 0, .85f, .8f);
        }

        /// <summary>The player's side of the canvas: the tent on the island from inside.</summary>
        public static Stage Tent()
        {
            var s = new Stage("Tent") { distance = 8.6f, view = Rect.MinMaxRect(-.7f, -.7f, .7f, .5f) };
            s.Put("tent_room", 0, 0, 0);
            s.Lamp(1.4f, 1.6f, .6f, "#ffd7a0", 1.25f, 4.6f);
            s.Lamp(-1.3f, 1.7f, .2f, "#ffd7a0", .55f, 4);
            s.field.canStand = p => Mathf.Abs(p.x) < 2.55f && p.y is > -1.85f and < 1.95f;
            s.furniture = new Furniture(s, true, Core.Save.Data.placed);
            return s;
        }

        /// <summary>The seaplane with its propeller, which turns as long as it is a child named that way.</summary>
        public static Transform Plane(Transform parent)
        {
            var plane = Library.Spawn("seaplane", parent).transform;
            var propeller = Library.Spawn("propeller", plane, new Vector3(0, 1.9f, 2.78f));
            propeller.name = "Propeller";
            return plane;
        }

        public static void Spin(Transform plane, float turns)
        {
            var p = plane.Find("Propeller");
            if (p) p.Rotate(0, 0, turns * 360 * Time.deltaTime, Space.Self);
        }

        public static Stage Sky(out Transform plane, out List<Transform> clouds)
        {
            var s = new Stage("Sky");
            IslandGround.Sea(s.root, -26, drift: new Vector2(9, 0));
            plane = Plane(s.root);
            plane.localRotation = Quaternion.Euler(0, 90, 0);
            clouds = new List<Transform>();
            for (var i = 0; i < 26; i++)
            {
                var near = i % 5 == 0;
                var c = s.Put(i % 2 == 0 ? "cloud_a" : "cloud_b", -70 + i * 5.7f, near ? -7 - i % 3 * 2 : -13 - i % 4 * 2.4f + (i % 3) * 5, near ? -4 - i % 3 : 12 + i * 11 % 38, 0, near ? 1.1f : 1.6f + i % 3 * .7f);
                c.GetComponent<Renderer>().shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
                clouds.Add(c.transform);
            }
            return s;
        }
    }
}
