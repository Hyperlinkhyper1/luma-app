using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using Heirloom.Core;
using Heirloom.UI;
using Heirloom.World;
using UnityEngine;

namespace Heirloom.Game
{
    /// <summary>
    /// Plays the game by itself to test it: -autoplay &lt;folder&gt;. It walks and presses like a player would,
    /// leaves pictures in the folder and ends with exit code 0 when it got to the end, or 1 when it got stuck.
    /// </summary>
    public sealed class Autopilot : MonoBehaviour
    {
        public static bool On { get; private set; }
        public static int Island { get; private set; }
        static string folder;
        static Autopilot it;
        readonly Queue<string> snaps = new();
        RenderTexture picture, over;
        List<Vector2> way;
        Vector2 goal;
        float stuck, wait, total;
        Vector2 last;

        public static void Start(GameObject on)
        {
            var args = Environment.GetCommandLineArgs();
            var i = Array.IndexOf(args, "-autoplay");
            if (i < 0) return;
            folder = args[i + 1];
            var n = Array.IndexOf(args, "-island");
            if (n >= 0) Island = int.Parse(args[n + 1]);
            On = true;
            Directory.CreateDirectory(folder);
            Time.captureFramerate = 30;
            QualitySettings.vSyncCount = 0;
            it = on.AddComponent<Autopilot>();
            it.picture = new RenderTexture(1600, 900, 24, RenderTextureFormat.ARGB32, RenderTextureReadWrite.sRGB) { antiAliasing = 4 };
            it.over = new RenderTexture(1600, 900, 24, RenderTextureFormat.ARGB32, RenderTextureReadWrite.sRGB);
            App.It.Rig.Camera.targetTexture = it.picture;
            Ui.It.Panel.targetTexture = it.over;
            Ui.It.Panel.clearColor = true;
            Ui.It.Panel.colorClearValue = Color.clear;
            Controls.steer = Vector2.zero;
            Application.logMessageReceived += (text, trace, type) =>
            {
                if (type is LogType.Exception or LogType.Error or LogType.Assert) it.Fail(text, trace);
            };
        }

        public static void Snap(string name)
        {
            if (On) it.snaps.Enqueue(name);
        }

        public static void Finish(string note, int code)
        {
            if (!On) return;
            File.WriteAllText(Path.Combine(folder, "result.txt"), note + $"\nseconds of play: {it.total:0}\nchapter: {Save.Data.chapter}\ntask: {Save.Data.task}\ntrees {Save.Data.trees}, stones {Save.Data.stones}, finds {Save.Data.finds}, coins {Save.Data.coins}, cleared {Save.Data.gone.Count}\nclosest to anybody: {it.nearest:0.00} m\n{Audio.Sound.Report}\n");
            it.StartCoroutine(it.End(code));
        }

        int failures;
        bool taking;

        void Fail(string text, string trace)
        {
            if (++failures > 3) return;
            File.AppendAllText(Path.Combine(folder, "errors.txt"), text + "\n" + trace + "\n");
            if (failures == 3) { enabled = false; Finish("STUCK: errors", 1); }
        }

        /// <summary>How long the graphics card takes for a picture of what is in view, at 1600 by 900.</summary>
        double Measure()
        {
            var one = new Texture2D(1, 1, TextureFormat.RGBA32, false);
            var watch = new System.Diagnostics.Stopwatch();
            for (var i = 0; i < 130; i++)
            {
                if (i == 10) watch.Start();
                App.It.Rig.Camera.Render();
                RenderTexture.active = picture;
                one.ReadPixels(new Rect(0, 0, 1, 1), 0, 0);
                RenderTexture.active = null;
            }
            return watch.Elapsed.TotalMilliseconds / 120;
        }

        IEnumerator End(int code)
        {
            if (code == 0) File.AppendAllText(Path.Combine(folder, "result.txt"), $"a frame takes {Measure():0.0} ms on {SystemInfo.graphicsDeviceName}\n");
            for (var i = 0; i < 6; i++) yield return null;
            Application.Quit(code);
        }

        IEnumerator Start()
        {
            while (true)
            {
                yield return new WaitForEndOfFrame();
                if (snaps.Count == 0) continue;
                var name = snaps.Dequeue();
                taking = true;
                System.Threading.Thread.Sleep(450);
                yield return null;
                yield return new WaitForEndOfFrame();
                Take(name);
                taking = false;
            }
        }

        void Take(string name)
        {
            Texture2D Read(RenderTexture from)
            {
                RenderTexture.active = from;
                var t = new Texture2D(from.width, from.height, TextureFormat.RGBA32, false);
                t.ReadPixels(new Rect(0, 0, from.width, from.height), 0, 0);
                RenderTexture.active = null;
                return t;
            }
            App.It.Rig.Camera.Render();
            var a = Read(picture);
            var b = Read(over);
            var pa = a.GetPixels32();
            var pb = name.StartsWith("cover") ? new Color32[pa.Length] : b.GetPixels32();
            for (var i = 0; i < pa.Length; i++)
            {
                var k = 255 - pb[i].a;
                pa[i] = new Color32((byte)Mathf.Min(255, pb[i].r + pa[i].r * k / 255), (byte)Mathf.Min(255, pb[i].g + pa[i].g * k / 255), (byte)Mathf.Min(255, pb[i].b + pa[i].b * k / 255), 255);
            }
            a.SetPixels32(pa);
            File.WriteAllBytes(Path.Combine(folder, name + ".jpg"), a.EncodeToJPG(88));
            Destroy(a);
            Destroy(b);
        }

        void Update()
        {
            total += Time.deltaTime;
            if (total > 900) { Finish("STUCK: took too long", 1); enabled = false; return; }
            Controls.steer = Vector2.zero;
            if (taking || snaps.Count > 0) return;
            wait -= Time.timeScale > 0 ? Time.deltaTime : 1 / 30f;
            var app = App.It;
            // It hears people out, and cuts them short once to test that as well.
            if (Ui.It.Typing && Ui.It.Lines != 3) wait = .5f;
            if (Ui.It.Busy)
            {
                stuck = 0;
                if (wait < 0 && Ui.It.answer != null) { wait = .5f; Ui.It.answer(); }
                return;
            }
            if (!app.Player || !app.Player.Control || app.Stage == null) return;
            if (chores != null) { Chore(); return; }
            var target = Target(out var spot);
            if (target == null) return;
            var at = app.Player.At;
            if (way == null || goal != target.Value)
            {
                goal = target.Value;
                way = app.Stage.field.Route(at, goal, Player.Size + .03f, close: spot.reach * .7f);
                if (way == null) { Finish($"STUCK: no way from {at} to {goal} in {app.Stage.root.name}", 1); enabled = false; return; }
            }
            foreach (var body in FindObjectsByType<Body>(FindObjectsSortMode.None))
            {
                var apart = Vector2.Distance(at, new Vector2(body.transform.position.x, body.transform.position.z));
                nearest = Mathf.Min(nearest, apart);
                if (apart < .45f) { Finish($"STUCK: walked into {body.name}, {apart:0.00} m", 1); enabled = false; return; }
            }
            if (spot is { verb: "do.talk" } && app.Player.Near == spot && pushed < 1.5f)
            {
                // Tries to walk through the person before it talks.
                pushed += Time.deltaTime;
                Controls.steer = (spot.at - at).normalized;
                return;
            }
            if (app.Player.Near != null && (spot == null || app.Player.Near == spot))
            {
                if (wait < 0) { wait = .5f; Controls.press = true; way = null; }
                return;
            }
            while (way.Count > 1 && (way[0] - at).magnitude < .22f) way.RemoveAt(0);
            Controls.steer = (way[0] - at).normalized;
            stuck = (at - last).magnitude < .004f ? stuck + Time.deltaTime : 0;
            last = at;
            if (stuck > 1.2f) way = null;
            // It walks from cell to cell and can end up against a corner, where a player would just step aside.
            if (stuck > .8f) Controls.steer = Quaternion.Euler(0, 0, total * 400 % 360) * Vector2.up;
            if (stuck > 7) { Finish($"STUCK: at {at} on the way to {goal} in {app.Stage.root.name}", 1); enabled = false; }
        }

        // After the story it moves furniture about, pulls a weed, plants a tree and hits a boulder, as a player would.

        Queue<(string what, Func<bool> act)> chores;
        float chore;

        public static void Chores()
        {
            if (!On) return;
            it.chores = it.Work();
        }

        void Chore()
        {
            if (chores.Count == 0) { chores = null; Finish("DONE", 0); enabled = false; return; }
            chore += Time.deltaTime;
            var (what, act) = chores.Peek();
            if (chore > 20) { Finish($"STUCK: chore {what}, at {App.It.Player.At} to {goal}, way {way?.Count}, near {App.It.Player.Near?.at} {App.It.Player.Near?.reach}, hand {Save.Data.InHand}, control {App.It.Player.Control}", 1); enabled = false; return; }
            if (wait > 0 || !act()) return;
            File.AppendAllText(Path.Combine(folder, "chores.txt"), what + "\n");
            chores.Dequeue();
            chore = 0;
            wait = .7f;
            way = null;
        }

        /// <summary>Walks until this is what the player would use.</summary>
        bool At(Spot spot)
        {
            if (spot == null) return false;
            if (App.It.Player.Near == spot) return true;
            var at = App.It.Player.At;
            if (way == null || goal != spot.at)
            {
                goal = spot.at;
                way = App.It.Stage.field.Route(at, goal, Player.Size + .03f, close: spot.reach * .95f);
                if (way == null) return false;
            }
            while (way.Count > 1 && (way[0] - at).magnitude < .22f) way.RemoveAt(0);
            var close = way.Count == 0 || (spot.at - at).magnitude < spot.reach;
            Controls.steer = (close ? spot.at - at : way[0] - at).normalized;
            return false;
        }

        Queue<(string, Func<bool>)> Work()
        {
            var q = new Queue<(string, Func<bool>)>();
            var data = Save.Data;
            Isle Isle() => App.It.Stage as Isle;
            Placed Find(string item, bool inside) => data.placed.Find(p => p.item == item && p.inside == inside);
            Spot Of(string item, bool inside)
            {
                var p = Find(item, inside);
                return p == null ? null : App.It.Stage.spots.Find(s => s.lift != null && (s.at - p.At).sqrMagnitude < 1e-4f);
            }
            void Lift(string item, bool inside) => q.Enqueue(("lift " + item, () =>
            {
                if (data.Count(item) > 0) return Find(item, inside) == null;
                if (At(Of(item, inside))) { Controls.lift = true; wait = 1; }
                return false;
            }));
            void Put(string item, bool inside, int turns, float x, float z)
            {
                Vector2 Goal() => inside ? new Vector2(x, z) : Isle().shape.camp + new Vector2(x, z);
                q.Enqueue(("hold " + item, () => { App.It.Player.Hold(item); return data.InHand == item; }));
                for (var i = 0; i < turns; i++) q.Enqueue(("turn " + item, () => Controls.turn = true));
                var tries = 0;
                q.Enqueue(("put down " + item, () =>
                {
                    if (data.Count(item) == 0) return true;
                    var at = App.It.Player.At;
                    var f = App.It.Stage.furniture;
                    if (tries == 0 && (Goal() - at).magnitude > .5f) { At(new Spot { at = Goal(), reach = .5f }); return false; }
                    // Turns round on the spot until there is room.
                    if (tries++ % 14 == 0) Controls.steer = Quaternion.Euler(0, 0, tries * 37) * Vector2.up;
                    else if (f.GhostFits && tries % 14 == 11) Snap("ghost-" + item);
                    else if (f.GhostFits && tries % 14 == 12) { Controls.press = true; wait = 1; }
                    return false;
                }));
            }
            void Door(bool inside) => q.Enqueue((inside ? "go in" : "go out", () =>
            {
                if (App.It.Stage is Isle != inside && !App.It.Story.Busy) return true;
                if (At(App.It.Stage.spots.Find(s => s.door))) { Controls.press = true; wait = 2; }
                return false;
            }));
            void Grow(string what, Func<Growth, bool> which, Func<bool> done) => q.Enqueue((what, () =>
            {
                if (done()) return true;
                var at = App.It.Player.At;
                if (aim == null || Isle().standing.All(s => s.spot != aim))
                    aim = Isle().standing.Where(s => which(s.growth) && !beyond.Contains(s.spot)).OrderBy(s => (s.growth.at - at).sqrMagnitude)
                        .FirstOrDefault(s => Isle().field.Route(at, s.spot.at, Player.Size + .03f, limit: 9000, close: s.spot.reach * .95f) != null).spot;
                if (At(aim)) { Controls.press = true; hits++; wait = 1; }
                return false;
            }));
            Door(true);
            Lift("lantern", true);
            Lift("crate", true);
            Lift("rug", true);
            Lift("chest", true);
            Lift("bedroll", true);
            Put("bedroll", true, 2, -.6f, .2f);
            Door(false);
            Put("chest", false, 1, 2.6f, -3.4f);
            Put("crate", false, 0, -1.2f, -3.6f);
            Put("lantern", false, 0, -1.2f, -2.9f);
            Put("rug", false, 0, .4f, -3.4f);
            q.Enqueue(("look at the camp", () => { Snap("camp"); return true; }));
            Lift("barrel", false);
            var weeds = 0;
            q.Enqueue(("empty hands", () => { App.It.Player.Choose(-1); aim = null; weeds = data.Count("weed"); return true; }));
            Grow("pull weeds", g => g.kind == GrowthKind.Weed, () => data.Count("weed") >= weeds + 3);
            q.Enqueue(("a sapling", () => { if (data.Count("sapling") == 0) data.Give("sapling", 1); aim = null; return true; }));
            q.Enqueue(("hold sapling", () => { App.It.Player.Hold("sapling"); return data.InHand == "sapling"; }));
            var steps = 0;
            q.Enqueue(("plant sapling", () =>
            {
                if (Find("sapling", false) != null) return true;
                if (steps++ % 14 < 3) Controls.steer = Quaternion.Euler(0, 0, steps / 14 * 47) * Vector2.up;
                else if (App.It.Stage.furniture.GhostFits && steps % 14 == 12) { Controls.press = true; wait = 1; }
                return false;
            }));
            q.Enqueue(("put away", () => { App.It.Player.Choose(-1); aim = null; hits = 0; return true; }));
            Grow("hit a boulder", g => g.model == "boulder", () => hits >= 2);
            var stones = data.stones;
            q.Enqueue(("the boulder stays", () => data.stones == stones && Isle().standing.Any(s => s.spot == aim)));
            q.Enqueue(("open the bag", () => { StartCoroutine(Ui.It.Bag()); return true; }));
            return q;
        }

        int hits;
        float pushed, nearest = 99;
        Spot aim;
        readonly HashSet<Spot> beyond = new();

        Vector2? Target(out Spot spot)
        {
            spot = App.It.Story.Target;
            if (spot != null) return spot.at;
            if (App.It.Stage is not Isle isle) return null;
            var kind = Save.Data.task switch { 0 => GrowthKind.Tree, 1 => GrowthKind.Stone, 2 => GrowthKind.Find, _ => (GrowthKind?)null };
            bool Fits((Growth growth, Spot spot) x) => !beyond.Contains(x.spot) && x.growth.model != "boulder" && (kind == null ? x.growth.kind is GrowthKind.Tree or GrowthKind.Stone : x.growth.kind == kind);
            if (aim != null && isle.standing.Any(x => x.spot == aim && Fits(x))) { spot = aim; return aim.at; }
            aim = null;
            var at = App.It.Player.At;
            foreach (var (_, s) in isle.standing.Where(Fits).OrderBy(x => (x.growth.at - at).sqrMagnitude))
            {
                if (isle.field.Route(at, s.at, Player.Size + .03f, limit: 6000, close: s.reach * .7f) == null) { beyond.Add(s); continue; }
                spot = aim = s;
                return s.at;
            }
            return null;
        }
    }
}
