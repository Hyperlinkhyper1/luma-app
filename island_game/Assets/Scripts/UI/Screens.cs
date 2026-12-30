using System;
using System.Collections;
using System.Linq;
using Heirloom.Art;
using Heirloom.Audio;
using Heirloom.Core;
using Heirloom.Game;
using Heirloom.World;
using UnityEngine;
using UnityEngine.UIElements;

namespace Heirloom.UI
{
    public enum Choice { None, New, Continue, Quit }

    public sealed partial class Ui
    {
        static TextField Field(string value, int length)
        {
            var f = new TextField { value = value, maxLength = length };
            f.AddToClassList("field");
            f.RegisterValueChangedCallback(e =>
            {
                var clean = Clean(e.newValue);
                if (clean != e.newValue) f.SetValueWithoutNotify(clean);
            });
            return f;
        }

        /// <summary>A name may hold anything but the signs that would turn into markup.</summary>
        public static string Clean(string name) => new(name.Where(c => c is not ('<' or '>' or '{' or '}' or '\\') && !char.IsControl(c)).ToArray());

        public IEnumerator Title(bool saved, Action<Choice> chosen)
        {
            var screen = Open("");
            var picked = Choice.None;
            screen.Add(Logo(Loc.T("title")));
            while (true)
            {
                var ask = false;
                var settings = false;
                picked = Choice.None;
                var menu = Box("title-menu");
                if (saved) menu.Add(Press(Loc.T("menu.continue"), () => picked = Choice.Continue, "btn warm"));
                menu.Add(Press(Loc.T("menu.new"), () => { if (saved) ask = true; else picked = Choice.New; }, saved ? "btn" : "btn warm"));
                menu.Add(Press(Loc.T("menu.settings"), () => settings = true));
                menu.Add(Press(Loc.T("menu.quit"), () => picked = Choice.Quit, "btn soft"));
                screen.Add(menu);
                yield return null;
                menu[0].Focus();
                answer = () => picked = App.Auto && saved ? Choice.Continue : Choice.New;
                while (picked == Choice.None && !ask && !settings) yield return null;
                menu.RemoveFromHierarchy();
                if (settings)
                {
                    var over = Box("layer center");
                    screen.Add(over);
                    yield return Settings(over);
                    over.RemoveFromHierarchy();
                    continue;
                }
                if (!ask) break;
                var sure = 0;
                var question = Say_(Loc.T("menu.overwrite"), "text");
                question.style.maxWidth = 620;
                question.style.marginBottom = 18;
                var keep = Press(Loc.T("menu.no"), () => sure = 1);
                var box = Box("layer center", Box("card center", question, Box("row", keep, Press(Loc.T("menu.yes"), () => sure = 2, "btn warm"))));
                screen.Add(box);
                yield return null;
                keep.Focus();
                while (sure == 0) yield return null;
                box.RemoveFromHierarchy();
                if (sure != 2) continue;
                picked = Choice.New;
                break;
            }
            Close(screen);
            chosen(picked);
        }

        /// <summary>The name of the game in fat, coloured letters that each stand a little differently.</summary>
        static VisualElement Logo(string text)
        {
            string[] colors = { "#ff8f6b", "#ffb845", "#7cc46a", "#4fb3b8", "#f58aa2" };
            var logo = Box("logo");
            var n = 0;
            foreach (var word in text.Split(' '))
            {
                var line = Box("logo-line");
                foreach (var c in word)
                {
                    var under = Say_(c.ToString(), "logo-letter logo-under", true);
                    var letter = Say_(c.ToString(), "logo-letter logo-over", true);
                    letter.style.color = Blob.Hex(colors[n % colors.Length]);
                    var one = Box("logo-one", under, letter);
                    one.style.rotate = new Rotate(n % 2 == 0 ? -4 : 4);
                    one.style.translate = new Translate(0, n % 3 * 5 - 5);
                    line.Add(one);
                    n++;
                }
                logo.Add(line);
            }
            return logo;
        }

        /// <summary>Makes the player's own character. The puppet on the stage changes along.</summary>
        public IEnumerator Maker(Look look, Puppet puppet, Action<string> done)
        {
            var screen = Open("");
            var card = Box("card maker");
            screen.Add(card);
            var name = Field(Save.Data.name, 14);
            var ready = false;
            Action refresh = null;
            void Changed(Act act = Act.None)
            {
                puppet.Wear(look);
                if (act != Act.None) puppet.Play(act);
                refresh?.Invoke();
            }

            VisualElement Row(string label, params VisualElement[] parts)
            {
                var r = Box("maker-row", Say_(label == null ? "" : Loc.T(label), "maker-label"));
                foreach (var p in parts) r.Add(p);
                card.Add(r);
                return r;
            }

            VisualElement Colors(string[] colors, Func<int> get, Action<int> set)
            {
                var r = Box("row wrap");
                for (var i = 0; i < colors.Length; i++)
                {
                    var n = i;
                    var b = Press("", () => { set(n); Changed(); }, "swatch");
                    b.style.backgroundColor = Blob.Hex(colors[i]);
                    r.Add(b);
                }
                refresh += () => { for (var i = 0; i < r.childCount; i++) r[i].EnableInClassList("swatch-on", i == get()); };
                return r;
            }

            VisualElement Steps(int count, Func<int> get, Action<int> set)
            {
                var label = Say_("", "count", true);
                refresh += () => label.text = $"{get() + 1}/{count}";
                return Box("row", Press("‹", () => { set((get() + count - 1) % count); Changed(); }, "arrow"), label, Press("›", () => { set((get() + 1) % count); Changed(); }, "arrow"));
            }

            card.Add(Say_(Loc.T("make.title"), "title", true));
            Row("make.name", name);
            Row("make.skin", Colors(Look.Skins, () => look.skin, v => look.skin = v));
            Row("make.hair", Steps(Look.HairStyles, () => look.hair, v => look.hair = v));
            Row(null, Colors(Look.HairColors, () => look.hairColor, v => look.hairColor = v));
            Row("make.eyes", Steps(Faces.EyeStyles, () => look.eyes, v => look.eyes = v));
            Row(null, Colors(Look.EyeColors, () => look.eyeColor, v => look.eyeColor = v));
            Row("make.top", Steps(Look.Tops.Length, () => look.top, v => look.top = v), Say_(Loc.T("make.pattern"), "maker-label"), Steps(Look.Patterns.Length, () => look.topPattern, v => look.topPattern = v));
            card[card.childCount - 1][2].style.marginLeft = 16;
            card[card.childCount - 1][2].style.width = 112;
            Row(null, Colors(Look.Cloths, () => look.topColor, v => look.topColor = v));
            Row("make.bottom", Steps(Look.Bottoms.Length, () => look.bottom, v => look.bottom = v));
            Row(null, Colors(Look.Cloths, () => look.bottomColor, v => look.bottomColor = v));
            Row("make.shoes", Colors(Look.Cloths, () => look.shoes, v => look.shoes = v));

            Button begin = null;
            begin = Press(Loc.T("make.start"), () =>
            {
                if (name.value.Trim().Length > 0) { ready = true; return; }
                begin.text = Loc.T("make.needname");
                name.Focus();
            }, "btn warm");
            name.RegisterValueChangedCallback(_ => begin.text = Loc.T("make.start"));
            var bottom = Box("row", Press(Loc.T("make.random"), () =>
            {
                var r = Look.Random(UnityEngine.Random.Range(0, 1 << 30));
                JsonUtility.FromJsonOverwrite(JsonUtility.ToJson(r), look);
                Changed(Act.Cheer);
                puppet.StartCoroutine(Settle(puppet));
            }, "btn soft"), Box("grow"), begin);
            card.Add(Box("grow"));
            card.Add(bottom);
            Changed();
            yield return null;
            name.Focus();
            App.Snap("maker");
            answer = () => { name.value = "Robin"; ready = true; };
            while (!ready) yield return null;
            Close(screen);
            done(name.value.Trim());
        }

        static IEnumerator Settle(Puppet puppet)
        {
            yield return new WaitForSeconds(1.1f);
            puppet.Act = Act.None;
        }

        public IEnumerator Islands(Action<IslandShape, string> done)
        {
            var screen = Open("");
            var column = Box("layer center");
            screen.Add(column);
            var head = Box("card", Say_(Loc.T("pick.title"), "title", true));
            head.style.paddingTop = head.style.paddingBottom = 10;
            head.style.marginBottom = 24;
            head[0].style.marginBottom = 4;
            column.Add(head);
            var row = Box("islands");
            column.Add(row);
            var all = IslandShape.All;
            var at = 0;
            var ready = false;
            var name = Field("", 16);
            var about = Say_("", "text");
            var facts = Say_("", "text", true);
            about.style.minHeight = 62;
            facts.style.color = Blob.Hex("#4f9a9b");
            var touched = false;
            name.RegisterValueChangedCallback(_ => touched = true);

            void Choose(int n)
            {
                at = n;
                for (var i = 0; i < row.childCount; i++) row[i].EnableInClassList("isle-on", i == n);
                about.text = Loc.T("isle." + all[n].id + ".text");
                facts.text = Loc.T("pick.lakes", "n", all[n].LakeCount) + "    " + Loc.T("pick.rivers", "n", all[n].RiverCount);
                if (!touched) name.SetValueWithoutNotify(Loc.T("isle." + all[n].id));
            }

            for (var i = 0; i < all.Length; i++)
            {
                var n = i;
                var b = Press("", () => Choose(n), "isle");
                b.Add(Picture(all[i].Map(372), "isle-map"));
                b.Add(Say_(Loc.T("isle." + all[i].id), "isle-name", true));
                b.RegisterCallback<FocusEvent>(_ => Choose(n));
                row.Add(b);
                yield return null;
            }
            var go = Press(Loc.T("pick.go"), () => { if (name.value.Trim().Length > 0) ready = true; else name.Focus(); }, "btn warm");
            var left = Box("grow", facts, about);
            left.style.width = 520;
            left.style.marginRight = 40;
            var label = Say_(Loc.T("pick.name"), "text", true);
            label.style.marginBottom = 6;
            var right = Box("", label, name);
            right.style.width = 420;
            right.style.marginRight = 22;
            var foot = Box("card row", left, right, go);
            foot.style.marginTop = 26;
            column.Add(foot);
            Choose(0);
            yield return null;
            row[0].Focus();
            yield return new WaitForSeconds(.4f);
            App.Snap("islands");
            answer = () => { Choose(App.AutoIsland); ready = true; };
            while (!ready) yield return null;
            Sound.Play("goal");
            Close(screen);
            done(all[at], name.value.Trim());
        }
    }
}
