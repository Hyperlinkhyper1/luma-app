using System;
using System.Collections;
using System.Collections.Generic;
using Heirloom.Art;
using Heirloom.Audio;
using Heirloom.Core;
using Heirloom.UI;
using Heirloom.World;
using UnityEngine;

namespace Heirloom.Game
{
    /// <summary>
    /// The story from the title screen to the island. Each chapter is a coroutine, and the saved game remembers
    /// which one was reached.
    /// </summary>
    public sealed class Story : MonoBehaviour
    {
        /// <summary>What the player is meant to go to now.</summary>
        public Spot Target { get; private set; }
        public bool Busy { get; private set; }

        static App It => App.It;
        static Ui Ui => Ui.It;
        static SaveData Data => Save.Data;
        Puppet alder, juno, driver;
        bool playing, told;
        float savedAt;

        static class Voice
        {
            public static readonly (string color, float pitch) You = ("#e0a035", 1.12f), Alder = ("#4f9a9b", .74f), Driver = ("#5c7fc0", .88f), Juno = ("#e8705f", 1.3f);
        }

        IEnumerator Start()
        {
            Ui.StartCoroutine(Ui.Fade(true, .01f));
            Save.Load();
            yield return Title();
        }

        IEnumerator Title()
        {
            Evening();
            Sound.Song("island");
            Sound.Around("jungle", .4f);
            yield return new WaitForSeconds(.4f);
            yield return Ui.Fade(false, 1);
            var saved = Save.Exists;
            App.Snap("title");
            App.Snap("cover-title");
            var choice = Choice.None;
            yield return Ui.Title(saved, c => choice = c);
            yield return Ui.Fade(true, .5f);
            if (choice == Choice.Quit) { Quit(); yield break; }
            if (choice == Choice.New)
            {
                Save.Fresh();
                yield return Create();
            }
            It.Player = It.Player ? It.Player : Player.Make(Data.look);
            It.Player.Puppet.Wear(Data.look);
            playing = true;
            var chapter = Data.chapter;
            while (true)
            {
                Data.chapter = chapter;
                Store(false);
                switch (chapter)
                {
                    case "lobby": yield return Lobby(); chapter = "street"; break;
                    case "street": yield return Street(); chapter = "airport"; break;
                    case "airport": yield return Airport(); chapter = "flight"; break;
                    case "flight": yield return Flight(); chapter = "arrival"; break;
                    case "arrival": yield return Arrival(); chapter = "island"; break;
                    case "island": yield return Island(); yield break;
                    default: yield return Home(); chapter = "lobby"; break;
                }
            }
        }

        /// <summary>Behind the title: the camp on the island when the sun is low, with someone at the fire.</summary>
        void Evening()
        {
            var isle = new Isle(IslandShape.Find("moonbay"), true);
            It.Enter(isle);
            var c = isle.shape.camp;
            var g = isle.shape.Height(c);
            var someone = Puppet.Make(Save.Exists ? Data.look : new Look { skin = 1, hair = 4, hairColor = 2, eyes = 0, eyeColor = 1, top = 2, topColor = 2, bottomColor = 4, shoes = 1 }, isle.root);
            someone.transform.position = new Vector3(c.x - 3.3f, g + .02f, c.y - 1.45f);
            someone.transform.rotation = Quaternion.Euler(0, 128, 0);
            someone.Act = Act.Sit;
            someone.Rest = Mouth.Grin;
            isle.Lamp(c.x - 2.2f, g + 1.1f, c.y - 2.2f, "#ff9d4d", 2.2f, 5);
            for (var i = 0; i < 7; i++)
            {
                var far = isle.Put(i % 2 == 0 ? "cloud_a" : "cloud_b", c.x - 44 + i * 15, 13 + i % 3 * 4, c.y + 62 + i % 2 * 12, i * 50, 2.2f + i % 3 * .5f);
                far.GetComponent<Renderer>().shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
            }
            Mood.Set(It.Sun, new Vector3(25, 50, 0), "#ffc480", 1.32f, "#9ca2cf", "#7e6e60", "#f6cfa6", 28, 130, .88f, "#544d66");
            It.Rig.Sky("#f6cfa6");
            // Nothing may stand between the camera and the camp.
            foreach (Transform x in isle.root)
            {
                var p = x.localPosition;
                if (p.z < c.y - 3.2f && p.z > c.y - 14 && Mathf.Abs(p.x - c.x + 2) < 8 && x.GetComponent<Renderer>() is { } seen && seen.bounds.size.y > .7f) x.gameObject.SetActive(false);
            }
            var t = 0f;
            var tick = isle.tick;
            isle.tick = dt => { tick(dt); t += dt; };
            It.Rig.Shot(() => (new Vector3(c.x - 3.4f + Mathf.Sin(t * .12f) * .35f, g + 1.9f + Mathf.Sin(t * .17f) * .08f, c.y - 9.6f), new Vector3(c.x - 2.5f, g + 1.75f, c.y), 38));
        }

        static void Quit() => Application.Quit();

        public void Keep()
        {
            if (playing && told && Data.chapter == "island" && It.Player && It.Stage is Isle) { Data.x = It.Player.At.x; Data.z = It.Player.At.y; }
            if (playing && !string.IsNullOrEmpty(Data.name)) Save.Write();
        }

        void Store(bool show)
        {
            savedAt = Time.time;
            if (told && Data.chapter == "island" && It.Player && It.Stage is Isle) { Data.x = It.Player.At.x; Data.z = It.Player.At.y; }
            if (!Save.Write()) Ui.Toast(null, Loc.T("hud.notsaved"));
            else if (show) Ui.Toast(null, Loc.T("hud.saved"));
        }

        void Update()
        {
            var player = It.Player;
            if (!playing || !player || !player.Control || Ui.Busy) return;
            if (Controls.Pause) StartCoroutine(Pause());
            else if (Controls.Bag) StartCoroutine(Ui.Bag());
            else if (It.Stage is Isle && Time.time - savedAt > 60) Store(false);
        }

        IEnumerator Pause()
        {
            var stop = false;
            yield return Ui.Pause(s => stop = s);
            if (!stop) yield break;
            Keep();
            playing = false;
            Quit();
        }

        // Help for telling the story.

        IEnumerator Say((string color, float pitch) voice, string who, string key, Puppet speaker = null, Gesture? first = null, Vector3? at = null)
        {
            if (speaker)
            {
                Speaks(speaker);
                speaker.Talk.Begin(first, at);
            }
            yield return Ui.Say(who == null ? Data.name : Loc.T(who), Loc.T(key), voice.color, voice.pitch, speaker);
            if (speaker && speaker.Act == Act.Talk) speaker.Act = circle.Contains(speaker) ? Act.Listen : Act.None;
        }

        // Conversations.

        readonly List<Puppet> circle = new();

        /// <summary>One of the people who talk has the word: the others look at them and listen.</summary>
        void Speaks(Puppet speaker)
        {
            if (speaker.Act != Act.Sit) speaker.Act = Act.Talk;
            speaker.Talk.audience.Clear();
            if (!circle.Contains(speaker)) return;
            foreach (var p in circle)
            {
                if (!p || p == speaker) continue;
                p.Act = Act.Listen;
                p.Talk.toward = speaker.transform;
                speaker.Talk.audience.Add(p.Talk);
            }
            speaker.Talk.toward = (speaker == It.Player.Puppet ? circle.Find(p => p && p != speaker) : It.Player.Puppet).transform;
        }

        /// <summary>
        /// Lets somebody and the player turn to each other. The player steps next to them when there is room, so that the
        /// camera sees both faces.
        /// </summary>
        IEnumerator Meet(Puppet other, bool step = true)
        {
            circle.Clear();
            circle.Add(other);
            circle.Add(It.Player.Puppet);
            var me = It.Player;
            other.Talk.toward = me.transform;
            me.Puppet.Talk.toward = other.transform;
            other.Act = Act.Listen;
            if (step)
            {
                var him = new Vector2(other.transform.position.x, other.transform.position.z);
                Vector2? best = null;
                foreach (var side in new[] { -1, 1 })
                {
                    var to = him + new Vector2(side * 1.02f, -.12f);
                    var half = (to + me.At) * .5f;
                    if (!It.Stage.field.Free(to, .25f) || !It.Stage.field.Free(half, .2f)) continue;
                    if (best == null || (to - me.At).sqrMagnitude < (best.Value - me.At).sqrMagnitude) best = to;
                }
                if (best != null)
                {
                    StartCoroutine(Turn(other.transform, () => Between(best.Value - him)));
                    yield return Walk(me.transform, me.Puppet, 2, best.Value);
                }
            }
            var d = new Vector2(other.transform.position.x, other.transform.position.z) - me.At;
            me.Aim(Between(d));
            me.Puppet.Act = Act.Listen;
            yield return Turn(other.transform, () => Between(-d));
        }

        /// <summary>The direction to the other, a little to the camera when they stand next to each other.</summary>
        static float Between(Vector2 d)
        {
            var away = Mathf.DeltaAngle(180, Mathf.Atan2(d.x, d.y) * Mathf.Rad2Deg);
            return 180 + (Mathf.Abs(away) < 115 ? Mathf.Clamp(away, -44, 44) : away);
        }

        static IEnumerator Turn(Transform who, Func<float> to)
        {
            for (var t = 0f; t < .4f; t += Time.deltaTime)
            {
                if (!who) yield break;
                who.rotation = Quaternion.Slerp(who.rotation, Quaternion.Euler(0, to(), 0), 1 - Mathf.Exp(-11 * Time.deltaTime));
                yield return null;
            }
        }

        /// <summary>The conversation is over: everybody stands and looks like before.</summary>
        void Part()
        {
            Ui.EndTalk();
            foreach (var p in circle)
            {
                if (!p) continue;
                p.Talk.toward = null;
                p.Talk.audience.Clear();
                if (p.Act is Act.Talk or Act.Listen) p.Act = Act.None;
            }
            circle.Clear();
        }

        /// <summary>The player says the answer that was picked, which is already on the button.</summary>
        IEnumerator Answer(string text)
        {
            var me = It.Player.Puppet;
            Speaks(me);
            me.Talk.Begin(Gesture.Open);
            me.Speaking = true;
            var last = 0;
            for (var t = 0f; last < text.Length && t < 1.4f; t += Time.deltaTime)
            {
                var n = Mathf.Min((int)(t * 24), text.Length);
                for (; last < n; last++)
                {
                    me.Talk.Say(text[last]);
                    if (last % 2 == 0 && char.IsLetter(text[last])) Sound.Speak(text[last], Voice.You.pitch);
                }
                yield return null;
            }
            me.Speaking = false;
            yield return new WaitForSeconds(.25f);
        }

        IEnumerator Think(string key)
        {
            yield return Say(Voice.You, null, key, It.Player.Puppet);
            Ui.EndTalk();
        }

        public Func<IEnumerator> Remark(string key) => () => Think(key);

        void Between(Transform a, Transform b, float far = 8.4f, float down = 34) => It.Rig.Look(() => (a.position + b.position) * .5f + Vector3.up * .5f, far, down);

        void Watch() => It.Rig.Follow(It.Player.transform, It.Stage);

        Puppet Cast(Look look, string name, float x, float z, float turn)
        {
            var p = Puppet.Make(look, It.Stage.root, name);
            p.transform.position = It.Stage.On(new Vector2(x, z));
            p.transform.rotation = Quaternion.Euler(0, turn, 0);
            Body.Give(p, It.Stage.field);
            if (name == "Alder") { p.Talk.energy = .75f; p.Talk.habits = new[] { Gesture.Explain, Gesture.Heart, Gesture.Open, Gesture.Chin }; }
            if (name == "Juno") { p.Talk.energy = 1.35f; p.Talk.habits = new[] { Gesture.Open, Gesture.Other, Gesture.Explain, Gesture.Shrug }; }
            if (name == "Driver") p.Talk.habits = new[] { Gesture.Explain, Gesture.Shrug, Gesture.Other };
            return p;
        }

        /// <summary>Turns someone to who they talk to, but never so far that the camera only sees their back.</summary>
        static void Face(Transform a, Transform b)
        {
            var d = b.position - a.position;
            var away = Mathf.DeltaAngle(180, Mathf.Atan2(d.x, d.z) * Mathf.Rad2Deg);
            a.rotation = Quaternion.Euler(0, 180 + Mathf.Clamp(away, -62, 62), 0);
        }

        IEnumerator Walk(Transform who, Puppet puppet, float speed, params Vector2[] way)
        {
            var player = who.GetComponent<Player>();
            puppet.Speed = speed;
            foreach (var to in way)
                while (true)
                {
                    if (!who) yield break;
                    var at = new Vector2(who.position.x, who.position.z);
                    var left = to - at;
                    var step = speed * Time.deltaTime;
                    if (left.magnitude <= step) { who.position = It.Stage.On(to); break; }
                    who.position = It.Stage.On(at + left.normalized * step);
                    var turn = Mathf.Atan2(left.x, left.y) * Mathf.Rad2Deg;
                    if (player) player.Face(to);
                    else who.rotation = Quaternion.Slerp(who.rotation, Quaternion.Euler(0, turn, 0), 1 - Mathf.Exp(-12 * Time.deltaTime));
                    yield return null;
                }
            puppet.Speed = 0;
        }

        IEnumerator Until(Func<bool> done, bool forget = true)
        {
            Busy = false;
            It.Player.Control = true;
            while (!done()) yield return null;
            It.Player.Control = false;
            Busy = true;
            Target = null;
            Ui.NoPrompt();
            if (forget) Ui.Goal(null);
        }

        void Enter(Stage stage, float x, float z, float turn)
        {
            It.Enter(stage);
            Target = null;
            Busy = true;
            It.Player.gameObject.SetActive(true);
            It.Player.Control = false;
            It.Player.Puppet.Speed = 0;
            It.Player.Puppet.Act = Act.None;
            It.Player.Take(null);
            It.Player.At = new Vector2(x, z);
            It.Player.Turn(turn);
            Watch();
            It.Rig.Snap();
        }

        void Indoors(string back)
        {
            Mood.Set(It.Sun, new Vector3(54, 26, 0), "#ffe7be", .84f, "#a89fb6", "#8c7b72", back, 60, 90, 0, "#5c5064");
            It.Rig.Sky(back);
        }

        // The chapters.

        IEnumerator Create()
        {
            var stage = new Stage("Maker");
            It.Enter(stage);
            stage.Put("rug", -1, 0, -1);
            stage.Put("pot_plant", -1.75f, 0, .7f, scale: 1.5f);
            stage.Floor(-.03f, "#78ae9a");
            Mood.Set(It.Sun, new Vector3(40, 28, 0), "#ffedd0", 1.12f, "#8ea4c2", "#7c7378", "#78ae9a", 8, 26, 1, "#443d52");
            It.Rig.Sky("#78ae9a");
            var puppet = Puppet.Make(Data.look, stage.root);
            puppet.transform.rotation = Quaternion.Euler(0, 180, 0);
            It.Rig.Shot(() => (new Vector3(.95f, 1.35f, -4.6f), new Vector3(.95f, .68f, 0), 30));
            Sound.Song("home");
            yield return Ui.Fade(false);
            if (App.Auto) StartCoroutine(Later(.8f, "creator"));
            if (App.Auto) yield return new WaitForSeconds(1.2f);
            var name = "";
            yield return Ui.Maker(Data.look, puppet, n => name = n);
            Data.name = name;
            puppet.Rest = Mouth.Grin;
            puppet.Play(Act.Cheer);
            Sound.Play("cheer");
            yield return new WaitForSeconds(1);
            yield return Ui.Fade(true);
        }

        static IEnumerator Later(float seconds, string snap)
        {
            yield return new WaitForSeconds(seconds);
            App.Snap(snap);
        }

        IEnumerator Home()
        {
            Enter(Places.Home(out var envelope), -.8f, .35f, 170);
            envelope.gameObject.SetActive(false);
            Indoors("#000000");
            Sound.Song("home");
            Sound.Around("street", .5f);
            Ui.Film(true);
            yield return Ui.Fade(false, 1.2f);
            yield return new WaitForSeconds(.5f);
            App.Snap("home");
            yield return Think("home.1");
            yield return new WaitForSeconds(.4f);
            envelope.gameObject.SetActive(true);
            Sound.Play("paper");
            It.Player.Face(new Vector2(1.15f, 2.2f));
            for (var t = 0f; t < 1; t += Time.deltaTime * 2)
            {
                envelope.localPosition = new Vector3(1.15f, .012f, Mathf.Lerp(2.75f, 1.72f, 1 - (1 - t) * (1 - t)));
                yield return null;
            }
            yield return Think("home.2");
            Ui.Film(false);

            var read = false;
            var out_ = false;
            var stage = It.Stage;
            stage.Add(-1.6f, .6f, "do.look", Remark("home.bed"), .8f);
            stage.Add(2.35f, 1.9f, "do.look", Remark("home.fridge"), .9f, 1.9f);
            stage.Add(.15f, .95f, "do.look", Remark("home.bucket"), .75f, .9f);
            stage.Add(-2.4f, -1.4f, "do.look", Remark("home.tv"), .95f, 1.5f);
            var door = stage.Add(1.15f, 2.2f, "do.leave", () =>
            {
                if (!read) return Think("home.wait");
                out_ = true;
                return Nothing();
            }, .85f, 2.3f);
            var letter = stage.Add(1.15f, 1.72f, "do.pick", null, 1f, .7f);
            letter.use = () => Open(letter, envelope, () => { read = true; Target = door; });
            Target = letter;
            Ui.Goal(Loc.T("goal.envelope"));
            if (!Controls.Pad) Ui.Hint(Loc.T("hud.move"));
            yield return Until(() => out_);
            Sound.Play("door");
            yield return Ui.Fade(true);
        }

        static IEnumerator Nothing() { yield break; }

        IEnumerator Open(Spot spot, Transform envelope, Action done)
        {
            var player = It.Player;
            player.Puppet.Play(Act.Grab);
            yield return new WaitForSeconds(.3f);
            Sound.Play("pickup");
            Destroy(envelope.gameObject);
            It.Stage.spots.Remove(spot);
            Ui.Goal(null);
            yield return new WaitForSeconds(.35f);
            player.Face(player.At + Vector2.down);
            player.Take("letter");
            player.Puppet.Act = Act.Read;
            It.Rig.Look(() => player.transform.position + Vector3.up * .6f, 6.4f);
            yield return new WaitForSeconds(1);
            App.Snap("reading");
            yield return Ui.Letter(Loc.T("letter.text"), Loc.T("letter.sign"), true);
            player.Take(null);
            player.Puppet.Gaze = Eyes.Wide;
            player.Puppet.Rest = Mouth.Round;
            yield return Think("home.3");
            player.Puppet.Gaze = Eyes.Open;
            player.Puppet.Rest = Mouth.Smile;
            Watch();
            done();
            Ui.Goal(Loc.T("goal.lobby"));
        }

        IEnumerator Lobby()
        {
            Enter(Places.Lobby(), 0, 3.0f, 180);
            Indoors("#000000");
            Sound.Song("home");
            Sound.Around("street", .4f);
            alder = Cast(Look.Notary, "Alder", 1.75f, .1f, 200);
            Sound.Play("ding");
            yield return Ui.Fade(false);
            StartCoroutine(Walk(It.Player.transform, It.Player.Puppet, 2.2f, new Vector2(0, 1.9f)));
            alder.Act = Act.Wave;
            yield return new WaitForSeconds(1.2f);
            alder.Act = Act.None;
            App.Snap("lobby");
            var talked = false;
            var man = It.Stage.Add(1.75f, .1f, "do.talk", null, 1.25f, 1.75f);
            man.use = () => { talked = true; return Nothing(); };
            Target = man;
            Ui.Goal(Loc.T("goal.alder"));
            yield return Until(() => talked);
            It.Stage.spots.Remove(man);

            Ui.Film(true);
            var me = It.Player;
            Between(alder.transform, me.transform, 6.6f);
            yield return Meet(alder);
            StartCoroutine(Later(.6f, "talk1"));
            yield return Say(Voice.Alder, "who.alder", "lobby.1", alder, Gesture.Bow);
            App.Snap("alder");
            var pick = 0;
            me.Puppet.Act = Act.Think;
            yield return Ui.Ask(new[] { Loc.T("lobby.ask1"), Loc.T("lobby.ask2") }, n => pick = n);
            StartCoroutine(Later(.5f, "talk2"));
            yield return Answer(Loc.T(pick == 0 ? "lobby.ask1" : "lobby.ask2"));
            yield return Say(Voice.Alder, "who.alder", pick == 0 ? "lobby.a1" : "lobby.a2", alder, pick == 0 ? Gesture.Heart : Gesture.Chin);
            yield return Say(Voice.Alder, "who.alder", "lobby.2", alder, Gesture.Shrug);
            StartCoroutine(Later(.7f, "talk3"));
            yield return Say(Voice.Alder, "who.alder", "lobby.3", alder, Gesture.Point, new Vector3(4.85f, 0, -1.2f));
            Part();
            Ui.Film(false);
            Watch();
            Ui.Goal(Loc.T("goal.car"));
            StartCoroutine(Walk(alder.transform, alder, 2.3f, new Vector2(3f, -1.6f), new Vector2(4.3f, -2.35f)));
            var out_ = false;
            Target = It.Stage.Add(4.85f, -1.2f, "do.leave", () => { out_ = true; return Nothing(); }, 1.0f, 2.3f);
            yield return Until(() => out_);
            Sound.Play("door");
            yield return Ui.Fade(true);
        }

        void Outside(string sky = "#b5e0ec")
        {
            Mood.Set(It.Sun, new Vector3(47, 34, 0), "#ffebc4", 1.12f, "#95b2c8", "#747664", sky, 60, 165, .82f, "#525c6b");
            It.Rig.Sky(sky);
        }

        IEnumerator Street()
        {
            Enter(Places.Street(out var limo), -4.6f, 2.3f, 150);
            Outside();
            Sound.Song("travel");
            Sound.Around("street", .8f);
            alder = Cast(Look.Notary, "Alder", -2.9f, 1.7f, 120);
            driver = Cast(Look.Driver, "Driver", 5.1f, .55f, 200);
            yield return Ui.Fade(false);
            StartCoroutine(Walk(alder.transform, alder, 2.4f, new Vector2(1.2f, 1.2f), new Vector2(2.9f, .75f)));
            Ui.Goal(Loc.T("goal.car"));
            var ride = false;
            Target = It.Stage.Add(4.1f, .3f, "do.ride", () => { ride = true; return Nothing(); }, 1.35f, 1.9f);
            StartCoroutine(Later(1.6f, "street"));
            yield return Until(() => ride);
            Ui.Film(true);
            Between(driver.transform, It.Player.transform, 7.4f, 45);
            yield return Meet(driver);
            StartCoroutine(Later(.6f, "talk4"));
            yield return Say(Voice.Driver, "who.driver", "street.1", driver, Gesture.Wave);
            Part();
            yield return Ui.Fade(true);
            Sound.Play("car_door");

            // The drive. The town repeats, so it lasts as long as they talk.
            It.Enter(Places.Drive(out limo));
            It.Player.gameObject.SetActive(false);
            Outside();
            Sound.Around("car", .55f);
            var x = 0f;
            var speed = 0f;
            It.Stage.tick = dt =>
            {
                speed = Mathf.MoveTowards(speed, 10, dt * 5);
                x += speed * dt;
                Places.Roll(limo, speed * dt);
                limo.localPosition = new Vector3(x % Places.Lap, Mathf.Abs(Mathf.Sin(x * .9f)) * .018f, -1.7f);
                limo.localRotation = Quaternion.Euler(0, 90, Mathf.Sin(x * .5f) * .5f);
            };
            It.Rig.Shot(() => (limo.position + new Vector3(-3.4f, 5.4f, -11.6f), limo.position + new Vector3(1.1f, 1.1f, 1.4f), 36));
            yield return Ui.Fade(false);
            yield return new WaitForSeconds(1.2f);
            App.Snap("drive");
            yield return Say(Voice.Alder, "who.alder", "drive.1");
            yield return Say(Voice.Alder, "who.alder", "drive.2");
            Ui.EndTalk();
            yield return new WaitForSeconds(1);
            yield return Ui.Fade(true, .8f);
        }

        IEnumerator Airport()
        {
            Enter(Places.Airport(out var plane), -6.4f, -.4f, 120);
            Outside();
            Sound.Song("travel");
            Sound.Around("waves", .5f);
            alder = Cast(Look.Notary, "Alder", -5.0f, -.9f, 270);
            juno = Cast(Look.Pilot, "Juno", 2.9f, -4.7f, 300);
            It.Stage.tick = _ => plane.localPosition = Places.Mooring + Vector3.up * (Mathf.Sin(Time.time * 1.1f) * .05f);
            Ui.Film(true);
            var look = 0f;
            It.Rig.Shot(() => (new Vector3(-9 + (look += Time.deltaTime) * .7f, 6.8f, -31), new Vector3(0, 1.2f, -4), 40));
            yield return Ui.Fade(false);
            App.Snap("harbour");
            App.Snap("cover-harbour");
            yield return new WaitForSeconds(3);
            yield return Ui.Fade(true, .3f);
            Between(alder.transform, It.Player.transform, 7);
            It.Rig.Snap();
            yield return Ui.Fade(false, .3f);
            yield return Meet(alder);
            StartCoroutine(Later(.7f, "talk5"));
            yield return Say(Voice.Alder, "who.alder", "port.1", alder, Gesture.Point, Places.Mooring);
            Part();
            Ui.Film(false);
            Watch();
            StartCoroutine(Walk(alder.transform, alder, 2.4f, new Vector2(-1, -2.6f), new Vector2(.2f, -4.7f)));
            Ui.Goal(Loc.T("goal.plane"));
            var there = false;
            Target = It.Stage.Add(1.7f, -4.9f, "do.board", () => { there = true; return Nothing(); }, 1.3f, 1.8f);
            StartCoroutine(Later(2.4f, "airport"));
            yield return Until(() => there);
            Ui.Film(true);
            Between(juno.transform, It.Player.transform, 7);
            yield return Meet(juno);
            StartCoroutine(Later(.6f, "talk6"));
            yield return Say(Voice.Juno, "who.juno", "port.2", juno, Gesture.Wave);
            App.Snap("juno");
            Part();
            yield return Ui.Fade(true);

            // Everyone is aboard: it taxies, lifts off the water and is gone.
            It.Player.gameObject.SetActive(false);
            alder.gameObject.SetActive(false);
            juno.gameObject.SetActive(false);
            Sound.Around("propeller", .8f);
            var t = 0f;
            var speed = 0f;
            var at = Places.Mooring;
            It.Stage.tick = dt =>
            {
                t += dt;
                speed = Mathf.Min(17, speed + dt * 3.4f);
                at.x -= speed * dt;
                if (speed > 12) at.y += (speed - 12) * dt * 1.0f;
                plane.localPosition = at;
                plane.localRotation = Quaternion.Euler(-Mathf.Clamp((speed - 10) * 2, 0, 11), -90, 0);
                Places.Spin(plane, 6);
                if (at.y < -.6f && Time.frameCount % 4 == 0) foreach (var side in new[] { -1.12f, 1.12f }) Places.Spray(new Vector3(at.x + 1.2f, -.72f, at.z + side), Mathf.Clamp(speed / 12, .3f, 1));
            };
            It.Rig.Shot(() => (new Vector3(at.x * .45f - 3, 5.5f + at.y * .3f, -32), at + new Vector3(0, 2, 0), 38));
            yield return Ui.Fade(false);
            yield return new WaitForSeconds(3.6f);
            App.Snap("takeoff");
            yield return new WaitForSeconds(1.8f);
            yield return Ui.Fade(true, .8f);
            Ui.Film(false);
        }

        static void Cruise(Transform plane, List<Transform> clouds, float t, float dt)
        {
            plane.localPosition = new Vector3(0, Mathf.Sin(t * .8f) * .28f, Mathf.Sin(t * .5f) * .3f);
            plane.localRotation = Quaternion.Euler(Mathf.Sin(t * .8f + 1) * 1.6f, 90, Mathf.Sin(t * .6f) * 3.4f);
            Places.Spin(plane, 6);
            foreach (var c in clouds)
            {
                var p = c.localPosition;
                p.x -= dt * (p.z < 0 ? 11 : 7);
                if (p.x < -72) p.x += 148;
                c.localPosition = p;
            }
        }

        IEnumerator Flight()
        {
            Target = null;
            Busy = true;
            It.Player.Control = false;
            It.Player.gameObject.SetActive(false);
            It.Enter(Places.Sky(out var plane, out var clouds));
            Mood.Set(It.Sun, new Vector3(40, 32, 0), "#ffebd0", 1.18f, "#89a8d0", "#6e869c", "#95d4ec", 70, 240, 1, "#3b4860");
            It.Rig.Sky("#95d4ec");
            Sound.Song("travel");
            Sound.Around("propeller", .4f);
            var t = 0f;
            It.Stage.tick = dt => { t += dt; Cruise(plane, clouds, t, dt); };
            It.Rig.Shot(() => (new Vector3(Mathf.Sin(t * .1f) * 5 + 5, 4.8f, -17), new Vector3(0, .4f, 0), 40));
            Ui.Film(true);
            yield return Ui.Fade(false, 1);
            yield return new WaitForSeconds(.8f);
            App.Snap("flight");
            yield return Say(Voice.Juno, "who.juno", "fly.1");
            yield return Say(Voice.Alder, "who.alder", "fly.2");
            Ui.EndTalk();
            Ui.Film(false);
            yield return Ui.Islands((shape, name) => { Data.shape = shape.id; Data.islandName = name; });
            Ui.Film(true);
            yield return Say(Voice.Juno, "who.juno", "fly.3");
            Ui.EndTalk();
            yield return Ui.Fade(true, .8f);
        }

        IEnumerator Arrival()
        {
            var isle = new Isle(IslandShape.Find(Data.shape));
            var way = isle.shape.DockDirection;
            var end = isle.shape.dock + way * 5.6f;
            Enter(isle, end.x, end.y, Mathf.Atan2(-way.x, -way.y) * Mathf.Rad2Deg);
            It.Player.gameObject.SetActive(false);
            Mood.Day(It.Sun);
            It.Rig.Sky("#a9e0f0");
            Sound.Song("travel");
            Sound.Around("propeller", .6f);
            Ui.Film(true);
            var plane = isle.plane;
            plane.gameObject.SetActive(true);
            var t = 0f;
            const float length = 6.5f;
            var splashed = false;
            var tick = isle.tick;
            var facing = Mathf.Atan2(-isle.heading.x, -isle.heading.z) * Mathf.Rad2Deg;
            isle.tick = dt =>
            {
                tick(dt);
                t += dt;
                var k = Mathf.Clamp01(t / length);
                var left = Mathf.Pow(1 - k, 1.9f);
                var high = Mathf.Max(0, (left - .3f) / .7f) * 15;
                plane.localPosition = isle.mooring + isle.heading * (left * 78) + Vector3.up * (high + (k >= 1 ? Mathf.Sin(Time.time * 1.1f) * .04f : 0));
                plane.localRotation = Quaternion.Euler(high > .1f ? 3 : 0, facing, 0);
                if (k < 1) Places.Spin(plane, Mathf.Lerp(6, 1, k));
                if (high <= 0 && left > .02f)
                {
                    if (!splashed) { splashed = true; Sound.Play("splash"); }
                    if (Time.frameCount % 4 == 0) foreach (var off in new[] { -1.12f, 1.12f }) { var foam = plane.position + isle.heading * 1.2f + new Vector3(-isle.heading.z, 0, isle.heading.x) * off; foam.y = .08f; Places.Spray(foam, .5f + left); }
                }
            };
            var side = new Vector3(-isle.heading.z, 0, isle.heading.x);
            if (Vector3.Dot(side, Vector3.right) < 0) side = -side;
            It.Rig.Shot(() => (isle.mooring - isle.heading * 15 + side * 9 + Vector3.up * 11, Vector3.Lerp(isle.mooring, plane.position, .75f) + Vector3.up * 1.5f, 42));
            yield return Ui.Fade(false, .8f);
            yield return new WaitForSeconds(2.2f);
            App.Snap("landing");
            yield return new WaitForSeconds(length - 2.2f);
            Sound.Around("waves", .55f);
            yield return Ui.Fade(true);

            It.Player.gameObject.SetActive(true);
            var cross = new Vector2(-way.y, way.x) * .5f;
            var a = isle.shape.dock + way * .7f;
            alder = Cast(Look.Notary, "Alder", a.x + cross.x * .8f, a.y + cross.y * .8f, 0);
            juno = Cast(Look.Pilot, "Juno", a.x - cross.x, a.y - cross.y, 0);
            It.Player.At = isle.shape.dock + way * 2.2f;
            It.Player.Face(a);
            Face(alder.transform, It.Player.transform);
            Face(juno.transform, It.Player.transform);
            Between(alder.transform, It.Player.transform, 8, 38);
            It.Rig.Snap();
            Sound.Song("island");
            yield return Ui.Fade(false);
            circle.AddRange(new[] { alder, juno, It.Player.Puppet });
            StartCoroutine(Later(.7f, "talk7"));
            yield return Say(Voice.Alder, "who.alder", "land.1", alder, Gesture.Open);
            App.Snap("welcome");
            yield return Say(Voice.Alder, "who.alder", "land.2", alder, Gesture.Heart);
            yield return Say(Voice.Juno, "who.juno", "land.3", juno);
            Part();
            juno.Act = Act.Wave;
            yield return new WaitForSeconds(.9f);
            yield return Ui.Fade(true);

            Destroy(alder.gameObject);
            Destroy(juno.gameObject);
            var shore = isle.shape.dock - way * .9f;
            It.Player.At = shore;
            It.Player.Turn(Mathf.Atan2(way.x, way.y) * Mathf.Rad2Deg);
            It.Player.Puppet.Act = Act.Wave;
            Sound.Around("propeller", .5f);
            t = 0;
            isle.tick = dt =>
            {
                tick(dt);
                t += dt;
                var gone = Mathf.Pow(t, 2.1f) * 1.5f;
                plane.localPosition = isle.mooring + isle.heading * gone + Vector3.up * Mathf.Max(0, gone - 14) * .3f;
                plane.localRotation = Quaternion.Euler(gone > 14 ? -9 : 0, facing + 180, 0);
                Places.Spin(plane, 6);
            };
            It.Rig.Shot(() => (new Vector3(shore.x, 4.7f, shore.y) - isle.heading * 11, new Vector3(shore.x, .8f, shore.y) + isle.heading * 9 + Vector3.up * Mathf.Min(6, t * .8f), 40));
            yield return Ui.Fade(false);
            yield return new WaitForSeconds(2.2f);
            App.Snap("goodbye");
            yield return new WaitForSeconds(2.2f);
            yield return Ui.Fade(true, .7f);
            plane.gameObject.SetActive(false);
            isle.tick = tick;
            Sound.Around("waves", .55f);
            It.Player.Puppet.Act = Act.None;
            It.Player.Turn(Mathf.Atan2(-way.x, -way.y) * Mathf.Rad2Deg);
            Watch();
            It.Rig.Snap();
            told = true;
            yield return Ui.Fade(false);
            yield return Think("land.4");
            Ui.Film(false);
        }

        IEnumerator Island()
        {
            Isle isle;
            if (told && It.Stage is Isle here) isle = here;
            else
            {
                isle = new Isle(IslandShape.Find(Data.shape));
                var start = new Vector2(Data.x, Data.z);
                if (start == Vector2.zero || !isle.field.Free(start, Player.Size)) start = isle.shape.dock - isle.shape.DockDirection * .9f;
                Enter(isle, start.x, start.y, 180);
                Mood.Day(It.Sun);
                It.Rig.Sky("#a9e0f0");
                Sound.Song("island");
                Sound.Around("waves", .55f);
                yield return Ui.Fade(false, .8f);
            }
            told = true;
            It.Player.WearHat(Data.hat);
            Data.Tidy();
            It.Player.InHand();
            isle.tent.use = () => Tent(isle);
            if (!Data.chestOpen)
            {
                Target = isle.tent;
                Ui.Goal(Loc.T("goal.tent"));
            }
            else ShowTask();
            Busy = false;
            It.Player.Control = true;
            App.Snap("island");
            if (App.Auto && Data.task > 3) Autopilot.Chores();
        }

        /// <summary>Inside the tent. The island waits outside, just as it was.</summary>
        IEnumerator Tent(Isle isle)
        {
            var player = It.Player;
            Busy = true;
            Data.x = player.At.x;
            Data.z = player.At.y;
            Sound.Play("paper");
            yield return Ui.Fade(true, .35f);
            player.Take(null);
            isle.furniture.NoGhost();
            It.Inside(Places.Tent());
            Indoors("#000000");
            var room = It.Stage;
            player.At = new Vector2(0, -.95f);
            player.Turn(0);
            Watch();
            It.Rig.Snap();
            var leave = false;
            var way = room.Add(0, -1.8f, "do.leave", () => { leave = true; return Nothing(); }, .72f, 1.4f);
            way.door = true;
            var things = room.furniture;
            things.chest = () => Chest(things.Lid, () => { things.Show(); Target = way; });
            things.Show();
            if (!Data.chestOpen) Target = things.ChestSpot;
            player.InHand();
            yield return Ui.Fade(false, .35f);
            App.Snap("tent");
            yield return Until(() => leave, false);
            yield return Ui.Fade(true, .35f);
            things.NoGhost();
            It.Back();
            isle.furniture.Show();
            Mood.Day(It.Sun);
            It.Rig.Sky("#a9e0f0");
            player.At = isle.tent.at + new Vector2(0, -.75f);
            player.Turn(180);
            Watch();
            It.Rig.Snap();
            if (!Data.chestOpen) Target = isle.tent;
            Sound.Play("paper");
            yield return Ui.Fade(false, .35f);
            Busy = false;
            player.Control = true;
        }

        IEnumerator Chest(Transform lid, Action done)
        {
            var player = It.Player;
            Target = null;
            Ui.Goal(null);
            player.Puppet.Act = Act.Open;
            yield return new WaitForSeconds(.35f);
            Sound.Play("chest");
            for (var t = 0f; t < 1; t += Time.deltaTime * 1.8f)
            {
                lid.localRotation = Quaternion.Euler(105 * Soft.Step(0, 1, t), 0, 0);
                yield return null;
            }
            Burst.Make("bit_puff", lid.position, 5, .9f, .8f, .2f, .5f, .2f);
            yield return new WaitForSeconds(.35f);
            yield return Ui.Loot(new[] { "axe", "pickaxe", "hat", "journal", "photo", "coins" });
            yield return Ui.Letter(Loc.T("note.text"), Loc.T("note.sign"), false);
            Data.chestOpen = true;
            Data.hat = true;
            Data.Tidy();
            Ui.Pay(20);
            StartCoroutine(Later(1, "coins"));
            player.WearHat(true);
            player.Puppet.Rest = Mouth.Grin;
            Sound.Play("cheer");
            player.Puppet.Play(Act.Cheer);
            yield return new WaitForSeconds(1.1f);
            player.Puppet.Act = Act.None;
            player.Puppet.Rest = Mouth.Smile;
            yield return Think("chest.after");
            if (!Controls.Pad) Ui.Hint(Loc.T("hud.bar"));
            done();
            ShowTask();
            Store(true);
        }

        static int Done(int task) => task switch
        {
            0 => Data.trees,
            1 => Data.stones,
            2 => Data.finds,
            _ => Data.trees + Data.stones,
        };

        static int Need(int task) => task switch { 0 or 1 => 3, 2 => 5, _ => 25 };

        static void ShowTask() => Ui.Goal(Data.task > 3 ? null : Loc.T("task." + Data.task, "n", Mathf.Min(Done(Data.task), Need(Data.task))));

        /// <summary>Called whenever something was cleared or found.</summary>
        public IEnumerator Progress()
        {
            if (!Data.chestOpen) yield break;
            if (Data.trees == 1 && Data.task == 0) { App.Snap("chopped"); App.Snap("cover-camp"); }
            while (Data.task <= 3 && Done(Data.task) >= Need(Data.task))
            {
                ShowTask();
                Sound.Play("cheer");
                It.Player.Puppet.Play(Act.Cheer);
                yield return new WaitForSeconds(1);
                It.Player.Puppet.Act = Act.None;
                yield return Think("task.done." + Data.task);
                App.Snap("task" + Data.task);
                Data.task++;
                Store(true);
                if (App.Auto && Data.task == 3) { yield return Ui.Bag(); yield return Ui.Pause(_ => { }); }
            }
            ShowTask();
            if (App.Auto && Data.task > 3) Autopilot.Chores();
        }
    }
}
