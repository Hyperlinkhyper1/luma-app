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
    /// <summary>Everything that is drawn over the game. A screen that waits for the player is a coroutine.</summary>
    public sealed partial class Ui : MonoBehaviour
    {
        public static Ui It { get; private set; }

        /// <summary>What the self-playing test presses on the screen that is open now.</summary>
        public Action answer;
        /// <summary>Whether somebody is in the middle of a sentence, and how many there were.</summary>
        public bool Typing { get; private set; }
        public int Lines { get; private set; }
        /// <summary>Whether a screen is open that the player has to deal with first.</summary>
        public bool Busy => open > 0;
        public PanelSettings Panel { get; private set; }

        VisualElement root, world, talk, choices, modal, goal, coins, toasts, prompt, hint, black, barTop, barBottom, next;
        Label talkText, tagText, goalText, coinsText, promptText, promptKey, liftText, liftKey, hintText;
        VisualElement tag, hud;
        int open;
        Vector3 promptAt;
        bool promptOn;

        public static Ui Make()
        {
            var made = new GameObject("Ui");
            DontDestroyOnLoad(made);
            var ui = made.AddComponent<Ui>();
            It = ui;
            ui.Build();
            return ui;
        }

        void Build()
        {
            Panel = Resources.Load<PanelSettings>("UI/Panel");
            var document = gameObject.AddComponent<UIDocument>();
            document.panelSettings = Panel;
            root = document.rootVisualElement;
            root.styleSheets.Add(Resources.Load<StyleSheet>("UI/Game"));
            root.AddToClassList("root");
            root.style.unityFontDefinition = Fonts.Normal;
            root.pickingMode = PickingMode.Ignore;

            world = Layer();
            prompt = Box("prompt row", promptKey = Say_("E", "key", true), promptText = Say_("", "goal-text"), liftKey = Say_("R", "key key-more", true), liftText = Say_("", "goal-text"));
            world.Add(prompt);
            Hide(prompt);

            hud = Layer();
            hud.AddToClassList("hud");
            goal = Box("goal row away", Box("goal-dot"), goalText = Say_("", "goal-text"));
            coins = Box("coins row away", Box("coins-icon"), coinsText = Say_("", "goal-text", true));
            toasts = Box("toasts");
            hint = Box("hint", hintText = Say_("", "hint-text"));
            hint.style.opacity = 0;
            hud.Add(goal);
            hud.Add(coins);
            hud.Add(toasts);
            BuildBar();
            hud.Add(hint);

            var bars = Layer();
            bars.Add(barTop = Box("bar bar-top"));
            bars.Add(barBottom = Box("bar bar-bottom"));

            var speech = Layer();
            talk = Box("talk", talkText = Say_("", "text talk-text"), tag = Box("tag", tagText = Say_("", "tag-text", true)), next = Box("next"));
            choices = Box("choices");
            speech.Add(talk);
            speech.Add(choices);

            black = Layer();
            black.AddToClassList("fade");
            black.pickingMode = PickingMode.Ignore;

            modal = Layer();
        }

        VisualElement Layer()
        {
            var v = new VisualElement { pickingMode = PickingMode.Ignore };
            v.AddToClassList("layer");
            root.Add(v);
            return v;
        }

        static VisualElement Box(string classes, params VisualElement[] children)
        {
            var v = new VisualElement { pickingMode = PickingMode.Ignore };
            foreach (var c in classes.Split(' ')) v.AddToClassList(c);
            foreach (var c in children) v.Add(c);
            return v;
        }

        static Label Say_(string text, string classes, bool bold = false)
        {
            var l = new Label(text) { pickingMode = PickingMode.Ignore };
            foreach (var c in classes.Split(' ')) l.AddToClassList(c);
            if (bold) l.style.unityFontDefinition = Fonts.Bold;
            return l;
        }

        static Button Press(string text, Action act, string classes = "btn")
        {
            var b = new Button(() =>
            {
                Sound.Play("tap");
                act();
            }) { text = text };
            b.RemoveFromClassList("unity-button");
            foreach (var c in classes.Split(' ')) b.AddToClassList(c);
            b.style.unityFontDefinition = Fonts.Bold;
            b.RegisterCallback<PointerEnterEvent>(_ => Sound.Play("hover"));
            return b;
        }

        static VisualElement Picture(Texture2D texture, string classes)
        {
            var v = Box(classes);
            v.style.backgroundImage = texture;
            return v;
        }

        static void Hide(VisualElement v) => v.style.display = DisplayStyle.None;
        static void Reveal(VisualElement v) => v.style.display = DisplayStyle.Flex;

        void LateUpdate()
        {
            ShowBar();
            if (promptOn && App.It && App.It.Rig)
            {
                var p = RuntimePanelUtils.CameraTransformWorldToPanel(root.panel, promptAt, App.It.Rig.Camera);
                prompt.style.left = p.x;
                prompt.style.top = p.y + Mathf.Sin(Time.time * 4) * 3;
            }
            next.style.scale = new Scale(Vector3.one * (1 + Mathf.Sin(Time.time * 6) * .12f));
        }

        // The things that are always in view.

        /// <summary>Says what the two keys do here. Either can be missing.</summary>
        public void Prompt(Vector3 at, string text, string lift = null, bool can = true)
        {
            promptAt = at;
            promptText.text = text;
            promptKey.text = Controls.UseName;
            liftText.text = lift;
            liftKey.text = Controls.LiftName;
            promptText.style.display = promptKey.style.display = text == null ? DisplayStyle.None : DisplayStyle.Flex;
            liftText.style.display = liftKey.style.display = lift == null ? DisplayStyle.None : DisplayStyle.Flex;
            liftKey.EnableInClassList("key-more", text != null);
            promptKey.EnableInClassList("key-no", !can);
            if (promptOn) return;
            promptOn = true;
            Reveal(prompt);
        }

        public void NoPrompt()
        {
            if (!promptOn) return;
            promptOn = false;
            Hide(prompt);
        }

        public void Goal(string text)
        {
            if (string.IsNullOrEmpty(text)) { goal.AddToClassList("away"); return; }
            if (goalText.text != text) Sound.Play("goal");
            goalText.text = text;
            goal.RemoveFromClassList("away");
        }

        /// <summary>Changes what the player has in coins. The amount is only in view while it changes.</summary>
        public void Pay(int change)
        {
            var from = Save.Data.coins;
            Save.Data.coins += change;
            if (paying != null) StopCoroutine(paying);
            paying = StartCoroutine(Count(from, Save.Data.coins));
        }

        Coroutine paying;

        IEnumerator Count(int from, int to)
        {
            coinsText.text = from.ToString();
            coins[0].style.backgroundImage = Icons.Get("coins");
            coins.RemoveFromClassList("away");
            yield return new WaitForSeconds(.55f);
            for (var t = 0f; t < 1; t += Time.deltaTime / .7f)
            {
                var now = Mathf.RoundToInt(Mathf.Lerp(from, to, t)).ToString();
                if (now != coinsText.text) Sound.Play("hover");
                coinsText.text = now;
                yield return null;
            }
            coinsText.text = to.ToString();
            Sound.Play("pickup");
            yield return new WaitForSeconds(2.2f);
            coins.AddToClassList("away");
            paying = null;
        }

        public void Film(bool on)
        {
            hud.EnableInClassList("gone", on);
            barTop.EnableInClassList("bar-on", on);
            barBottom.EnableInClassList("bar-on", on);
        }

        public void Hint(string text) => StartCoroutine(HintFor(text));

        IEnumerator HintFor(string text)
        {
            hintText.text = text;
            hint.style.opacity = 1;
            yield return new WaitForSeconds(7);
            hint.style.opacity = 0;
        }

        public void Toast(string icon, string text) => StartCoroutine(ToastFor(icon, text));

        IEnumerator ToastFor(string icon, string text)
        {
            var t = Box("toast toast-off row", Say_(text, "goal-text", true));
            if (icon != null) t.Insert(0, Picture(Icons.Get(icon), "toast-icon"));
            toasts.Add(t);
            yield return null;
            t.RemoveFromClassList("toast-off");
            yield return new WaitForSeconds(2.2f);
            t.AddToClassList("toast-off");
            yield return new WaitForSeconds(.3f);
            t.RemoveFromHierarchy();
        }

        public IEnumerator Fade(bool dark, float seconds = .5f)
        {
            var from = black.resolvedStyle.opacity;
            for (var t = 0f; t < 1; t += Time.deltaTime / seconds)
            {
                black.style.opacity = Mathf.Lerp(from, dark ? 1 : 0, Mathf.SmoothStep(0, 1, t));
                yield return null;
            }
            black.style.opacity = dark ? 1 : 0;
        }

        // Talking.

        public IEnumerator Say(string who, string text, string color, float pitch, Puppet speaker = null)
        {
            open++;
            tag.style.display = who == null ? DisplayStyle.None : DisplayStyle.Flex;
            tagText.text = who;
            tag.style.backgroundColor = Art.Blob.Hex(color);
            talkText.text = "";
            talk.AddToClassList("talk-on");
            Hide(next);
            if (speaker) speaker.Speaking = true;
            yield return null;
            var shown = 0f;
            var last = 0;
            var skip = false;
            answer = () => Controls.press = true;
            Typing = true;
            Lines++;
            while (shown < text.Length)
            {
                var rate = last > 0 && ".!?,。！？，".IndexOf(text[last - 1]) >= 0 ? 7f : text[0] > 0x2e80 ? 20f : 44f;
                shown += Time.deltaTime * (last > 0 && last < text.Length && text[last] != ' ' ? 44f : rate);
                if (Controls.Next) skip = true;
                if (skip) shown = text.Length;
                var n = Mathf.Min((int)shown, text.Length);
                if (n != last)
                {
                    if (speaker && !skip) for (var i = last; i < n; i++) speaker.Talk.Say(text[i]);
                    if (!skip && n % 2 == 0 && char.IsLetter(text[n - 1])) Sound.Speak(text[n - 1], pitch);
                    talkText.text = text[..n] + "<color=#00000000>" + text[n..] + "</color>";
                    last = n;
                }
                yield return null;
            }
            Typing = false;
            talkText.text = text;
            if (speaker) speaker.Speaking = false;
            Reveal(next);
            yield return null;
            while (!Controls.Next) yield return null;
            Sound.Play("next");
            open--;
        }

        public void EndTalk()
        {
            talk.RemoveFromClassList("talk-on");
            answer = null;
        }

        public IEnumerator Ask(string[] options, Action<int> chosen)
        {
            open++;
            Hide(next);
            var picked = -1;
            choices.Clear();
            for (var i = 0; i < options.Length; i++)
            {
                var n = i;
                choices.Add(Press(options[i], () => picked = n, i == 0 ? "btn" : "btn"));
            }
            answer = () => picked = 0;
            yield return null;
            choices[0].Focus();
            while (picked < 0) yield return null;
            choices.Clear();
            answer = null;
            open--;
            yield return null;
            chosen(picked);
        }

        // Screens over the game.

        VisualElement Open(string classes)
        {
            open++;
            NoPrompt();
            var v = Box("layer " + classes);
            v.pickingMode = PickingMode.Position;
            modal.Add(v);
            return v;
        }

        void Close(VisualElement v)
        {
            v.RemoveFromHierarchy();
            answer = null;
            open--;
        }

        public IEnumerator Letter(string text, string sign, bool seal)
        {
            var screen = Open("center dim");
            var body = Say_(text, "letter-text");
            var name = Say_(sign, "letter-sign");
            body.style.unityFontDefinition = name.style.unityFontDefinition = Fonts.Hand(text + sign);
            var paper = Box("letter letter-off", body, name);
            if (seal) paper.Add(Box("seal"));
            screen.Add(paper);
            Sound.Play("paper");
            yield return null;
            yield return null;
            paper.RemoveFromClassList("letter-off");
            yield return new WaitForSeconds(.7f);
            App.Snap("letter-" + (seal ? "alder" : "barnaby"));
            answer = () => Controls.press = true;
            while (!Controls.Next) yield return null;
            Sound.Play("paper");
            paper.AddToClassList("letter-off");
            yield return new WaitForSeconds(.4f);
            Close(screen);
        }

        public IEnumerator Loot(string[] items)
        {
            var screen = Open("center dim");
            var slots = Box("slots");
            foreach (var item in items) slots.Add(Slot(item, Loc.T("item." + item), 0));
            var done = false;
            var take = Press(Loc.T("chest.take"), () => done = true);
            screen.Add(Box("card center", Say_(Loc.T("chest.title"), "title", true), slots, take));
            Sound.Play("treasure");
            yield return null;
            take.Focus();
            yield return new WaitForSeconds(.3f);
            App.Snap("chest");
            answer = () => done = true;
            while (!done) yield return null;
            Close(screen);
        }

        static VisualElement Slot(string icon, string text, int count)
        {
            var slot = Box("slot", Picture(Icons.Get(icon), "slot-icon"), Say_(text, "slot-text"));
            if (count > 0) slot.Add(Say_(count.ToString(), "slot-count", true));
            return slot;
        }

        /// <summary>The menu during the game. The result says whether to stop playing.</summary>
        public IEnumerator Pause(Action<bool> result)
        {
            var before = Time.timeScale;
            Time.timeScale = 0;
            var screen = Open("center dim");
            var picked = 0;
            var seen = false;
            while (true)
            {
                picked = 0;
                var resume = Press(Loc.T("menu.resume"), () => picked = 1);
                var card = Box("card center", Say_(Loc.T("title"), "title", true), resume, Press(Loc.T("menu.settings"), () => picked = 2, "btn soft"), Press(Loc.T("menu.savequit"), () => picked = 3, "btn soft"));
                screen.Add(card);
                yield return null;
                resume.Focus();
                if (!seen) App.Snap("pause");
                answer = () => picked = App.Auto && !seen ? 2 : 1;
                while (picked == 0)
                {
                    if (Controls.Back) picked = 1;
                    yield return null;
                }
                card.RemoveFromHierarchy();
                if (picked != 2) break;
                seen = true;
                yield return Settings(screen);
            }
            Close(screen);
            Time.timeScale = before;
            yield return null;
            result(picked == 3);
        }

        IEnumerator Settings(VisualElement screen)
        {
            var done = false;
            Slider Volume(float value, Action<float> set)
            {
                var s = new Slider(0, 1) { value = value };
                s.AddToClassList("slider");
                s.RegisterValueChangedCallback(e => set(e.newValue));
                return s;
            }
            var full = Press(Loc.T(Screen.fullScreen ? "set.on" : "set.off"), () => { }, "btn soft small");
            full.clicked += () =>
            {
                var on = !Screen.fullScreen;
                if (on) Screen.SetResolution(Display.main.systemWidth, Display.main.systemHeight, FullScreenMode.FullScreenWindow);
                else Screen.SetResolution(1600, 900, FullScreenMode.Windowed);
                full.text = Loc.T(on ? "set.on" : "set.off");
            };
            VisualElement Row(string label, VisualElement control)
            {
                var r = Box("maker-row", Say_(Loc.T(label), "maker-label"), control);
                r[0].style.width = 240;
                return r;
            }
            var back = Press(Loc.T("menu.back"), () => done = true);
            var card = Box("card", Say_(Loc.T("menu.settings"), "title", true),
                Row("set.music", Volume(Sound.MusicVolume, v => Sound.MusicVolume = v)),
                Row("set.sound", Volume(Sound.EffectVolume, v => { Sound.EffectVolume = v; Sound.Play("hover"); })),
                Row("set.fullscreen", full), Box("center", back));
            screen.Add(card);
            yield return null;
            back.Focus();
            App.Snap("settings");
            answer = () => done = true;
            while (!done && !Controls.Back) yield return null;
            Sound.Keep();
            card.RemoveFromHierarchy();
            yield return null;
        }
    }
}
