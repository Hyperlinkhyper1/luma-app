using System;
using System.Collections;
using System.Collections.Generic;
using Heirloom.Audio;
using Heirloom.Core;
using Heirloom.Game;
using UnityEngine;
using UnityEngine.UIElements;

namespace Heirloom.UI
{
    /// <summary>What the player carries: the hotbar at the bottom of the screen and the bag.</summary>
    public sealed partial class Ui
    {
        VisualElement bar;
        readonly List<VisualElement> barSlots = new();
        Label barName;
        string barLooks;

        void BuildBar()
        {
            bar = Box("hotbar row bar-away");
            for (var i = 0; i < SaveData.BarSize; i++)
            {
                var slot = Box("bar-slot", Box("bar-icon"), Say_("", "bar-count", true), Say_((i + 1).ToString(), "bar-key", true));
                slot.pickingMode = PickingMode.Position;
                var n = i;
                slot.RegisterCallback<PointerDownEvent>(_ =>
                {
                    if (!Busy && App.It.Player && App.It.Player.Control) App.It.Player.Choose(Save.Data.hand == n ? -1 : n);
                });
                barSlots.Add(slot);
                bar.Add(slot);
            }
            barName = Say_("", "bar-name", true);
            bar.Add(barName);
            hud.Add(bar);
        }

        /// <summary>Keeps the hotbar as the saved game says, and only draws it again when that changed.</summary>
        void ShowBar()
        {
            var data = Save.Data;
            var on = App.It && App.It.Stage?.furniture != null && data.bar.Count > 0 && App.It.Player && App.It.Player.gameObject.activeInHierarchy && !Busy;
            bar.EnableInClassList("bar-away", !on);
            if (data.bar.Count == 0) return;
            var looks = data.hand + "|";
            foreach (var b in data.bar) looks += b + data.Count(b) + ",";
            if (looks == barLooks) return;
            barLooks = looks;
            for (var i = 0; i < barSlots.Count; i++)
            {
                var item = data.bar[i];
                var slot = barSlots[i];
                slot.EnableInClassList("bar-held", i == data.hand);
                slot[0].style.backgroundImage = item == "" ? null : Icons.Get(item);
                var count = data.Count(item);
                ((Label)slot[1]).text = count.ToString();
                slot[1].style.display = count > 1 ? DisplayStyle.Flex : DisplayStyle.None;
            }
            var held = data.InHand;
            barName.text = held == null ? "" : Loc.T("item." + held);
            barName.style.display = held == null ? DisplayStyle.None : DisplayStyle.Flex;
            // The name hangs over the place that is in hand.
            barName.style.left = data.hand * 82 + 47;
        }

        /// <summary>A soft shape without a straight line, like a pillow.</summary>
        static void Pillow(VisualElement v, string color, float wobble = .018f)
        {
            v.generateVisualContent += c =>
            {
                var r = v.contentRect;
                if (r.width < 1) return;
                var p = c.painter2D;
                p.fillColor = Art.Blob.Hex(color);
                p.BeginPath();
                const int n = 120;
                for (var i = 0; i <= n; i++)
                {
                    var a = i * Mathf.PI * 2 / n;
                    var x = Mathf.Cos(a);
                    var y = Mathf.Sin(a);
                    var k = 1 + wobble * (Mathf.Sin(a * 3 + .7f) + Mathf.Sin(a * 5 + 2) * .6f) - wobble * 1.6f;
                    var at = r.center + new Vector2(Mathf.Sign(x) * Mathf.Pow(Mathf.Abs(x), .42f) * r.width * .5f * k, Mathf.Sign(y) * Mathf.Pow(Mathf.Abs(y), .5f) * r.height * .5f * k);
                    if (i == 0) p.MoveTo(at);
                    else p.LineTo(at);
                }
                p.ClosePath();
                p.Fill();
            };
        }

        public IEnumerator Bag()
        {
            const int cells = 30;
            var data = Save.Data;
            data.Tidy();
            var screen = Open("center pockets-dim");
            var shade = Box("pockets-shade");
            Pillow(shade, "#7a5f3a40");
            var back = Box("pockets-back");
            Pillow(back, "#fdf7e0");
            var grid = Box("pockets-grid");
            var strip = Box("pockets-strip row");
            var purse = Box("purse row", Picture(Icons.Get("coins"), "purse-icon"), Say_(data.coins.ToString("N0"), "purse-text", true));
            var bubble = Box("item-name", Say_("", "item-name-text", true));
            var menu = Box("item-menu");
            var panel = Box("pockets pockets-off", shade, back, Say_(Loc.T("hud.bag"), "pockets-title", true), grid, strip, purse, bubble, menu);
            panel.pickingMode = PickingMode.Position;
            screen.Add(panel);
            Hide(bubble);
            Hide(menu);
            var done = false;
            string next = null;
            Button from = null;

            // By its place in the panel, which is still growing when it opens.
            Vector2 Middle(VisualElement cell) => cell.parent.layout.position + cell.layout.center;

            void Name(VisualElement cell, string text)
            {
                if (menu.style.display == DisplayStyle.Flex) return;
                ((Label)bubble[0]).text = text;
                var at = Middle(cell);
                bubble.style.left = at.x;
                bubble.style.top = at.y - 50;
                Reveal(bubble);
            }

            void Shut()
            {
                Hide(menu);
                from?.Focus();
            }

            Button Cell(string item, int count, Action act, string classes)
            {
                var cell = Press("", act, classes);
                if (item != "")
                {
                    cell.Add(Picture(Icons.Get(item), "cell-icon"));
                    if (count > 1) cell.Add(Say_(count.ToString(), "cell-count", true));
                    cell.RegisterCallback<PointerEnterEvent>(_ => Name(cell, Loc.T("item." + item)));
                    cell.RegisterCallback<FocusEvent>(_ => Name(cell, Loc.T("item." + item)));
                    cell.RegisterCallback<PointerLeaveEvent>(_ => Hide(bubble));
                }
                else cell.focusable = false;
                return cell;
            }

            void Choices(string item, Button cell)
            {
                from = cell;
                menu.Clear();
                Hide(bubble);
                void One(string key, Action act)
                {
                    var b = Press(Loc.T(key), () => { Hide(menu); act(); }, "item-choice");
                    menu.Add(b);
                }
                if (item is "axe" or "pickaxe") One("bag.hold", () => { App.It.Player.Hold(item); done = true; });
                if (Furniture.Is(item))
                {
                    if (App.It.Stage.furniture != null) One(Furniture.Kinds[item].sapling ? "do.plant" : "do.place", () => { App.It.Player.Hold(item); done = true; });
                }
                if (item is "journal" or "photo") One(item == "journal" ? "do.read" : "do.look", () => { next = item; done = true; });
                if (item == "hat") One(data.hat ? "bag.off" : "bag.wear", () => { App.It.Player.StartCoroutine(App.It.Player.UseItem("hat")); Fill(item); });
                var there = data.bar.IndexOf(item);
                One(there >= 0 ? "bag.frombar" : "bag.tobar", () =>
                {
                    if (there >= 0) data.bar[there] = "";
                    else data.ToBar(item, true);
                    App.It.Player.InHand();
                    Fill(item);
                });
                One("bag.nothing", Shut);
                Reveal(menu);
                var at = Middle(cell);
                menu.style.left = Mathf.Min(at.x + 34, 760);
                menu.style.top = at.y - 30;
                menu[0].Focus();
            }

            void Fill(string focus)
            {
                grid.Clear();
                strip.Clear();
                Hide(bubble);
                var all = data.Everything();
                Button first = null;
                for (var i = 0; i < Mathf.Max(cells, all.Count); i++)
                {
                    var item = i < all.Count ? all[i].item : "";
                    Button cell = null;
                    cell = Cell(item, item == "" ? 0 : all[i].count, () => { if (item != "") Choices(item, cell); }, item == "" ? "cell cell-empty" : "cell");
                    if (item == "") cell.Add(Box("cell-dot"));
                    else if (data.bar.Contains(item)) cell.Add(Box("cell-mark"));
                    grid.Add(cell);
                    if (item != "" && (first == null || item == focus)) first = cell;
                }
                for (var i = 0; i < data.bar.Count; i++)
                {
                    var n = i;
                    var cell = Cell(data.bar[i], data.Count(data.bar[i]), () =>
                    {
                        if (data.bar[n] == "") return;
                        data.bar[n] = "";
                        App.It.Player.InHand();
                        Fill(null);
                    }, "cell strip-cell");
                    cell.Add(Say_((i + 1).ToString(), "strip-key", true));
                    strip.Add(cell);
                }
                if (data.bar.Count == 0) Hide(strip);
                first?.schedule.Execute(() => first.Focus()).StartingIn(60);
            }

            Fill(null);
            Sound.Play("paper", .7f, 1.25f);
            yield return null;
            panel.RemoveFromClassList("pockets-off");
            if (App.Auto)
            {
                yield return new WaitForSecondsRealtime(.4f);
                App.Snap("bag");
                yield return new WaitForSecondsRealtime(.6f);
                var all = data.Everything();
                var i = Mathf.Max(0, all.FindIndex(s => Furniture.Is(s.item)));
                if (all.Count > 0) { Choices(all[i].item, (Button)grid[i]); App.Snap("bag-menu"); }
            }
            answer = () => done = true;
            while (!done)
            {
                if (Controls.Bag) done = true;
                if (Controls.Back) { if (menu.style.display == DisplayStyle.Flex) Shut(); else done = true; }
                yield return null;
            }
            panel.AddToClassList("pockets-off");
            for (var t = 0f; t < .12f; t += Time.unscaledDeltaTime) yield return null;
            Close(screen);
            yield return null;
            if (next != null) yield return App.It.Player.UseItem(next);
        }
    }
}
