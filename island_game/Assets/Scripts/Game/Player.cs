using System.Collections;
using Heirloom.Audio;
using Heirloom.Art;
using Heirloom.Core;
using Heirloom.UI;
using UnityEngine;

namespace Heirloom.Game
{
    /// <summary>The player's character: walks where the keys say and uses what is near.</summary>
    public sealed class Player : MonoBehaviour
    {
        public const float Size = .26f;
        const float Walk = Heirloom.Game.Puppet.Walking, Run = Heirloom.Game.Puppet.Running;

        public Puppet Puppet { get; private set; }
        public bool Control { get; set; }
        public Spot Near { get; private set; }
        GameObject hat, tool;
        float hole;
        string toolName;
        float speed, turn;

        public Vector2 At
        {
            get => new(transform.position.x, transform.position.z);
            set => transform.position = App.It.Stage.On(value);
        }

        public static Player Make(Look look)
        {
            var made = new GameObject("Player");
            DontDestroyOnLoad(made);
            var player = made.AddComponent<Player>();
            player.Puppet = Puppet.Make(look, made.transform);
            player.Puppet.Stepped += player.Step;
            return player;
        }

        void Step(float run)
        {
            if (App.It.Stage == null || !gameObject.activeInHierarchy) return;
            var ground = App.It.Stage.steps(At);
            Sound.Play(ground, Mathf.Lerp(.36f, .5f, run), Random.Range(.92f, 1.08f));
            if (run > .6f && ground is "step_sand" or "step_grass") Burst.Make("bit_puff", transform.position - transform.forward * .12f + Vector3.up * .05f, 2, .5f, .42f, .3f, .42f, .06f);
        }

        public void WearHat(bool on)
        {
            if (on && !hat) hat = Library.Spawn("straw_hat", Puppet.Hat, scale: 1.1f);
            if (hat) hat.SetActive(on);
            Puppet.Cover(on);
        }

        public Vector2 Forward => new(Mathf.Sin(turn * Mathf.Deg2Rad), Mathf.Cos(turn * Mathf.Deg2Rad));

        /// <summary>Chooses a place on the hotbar, or puts away what is in hand with -1.</summary>
        public void Choose(int slot)
        {
            var data = Save.Data;
            data.Tidy();
            slot = slot < data.bar.Count ? slot : -1;
            if (data.hand == slot) return;
            data.hand = slot;
            Sound.Play("hover", 2.4f);
            InHand();
        }

        /// <summary>Takes something from the bag in hand, and gives it a place on the hotbar for that.</summary>
        public void Hold(string item) => Choose(Save.Data.ToBar(item, true));

        /// <summary>Shows what the hotbar says that is in hand.</summary>
        public void InHand() => Take(Save.Data.InHand is "axe" or "pickaxe" ? Save.Data.InHand : null);

        /// <summary>Puts a tool in the hand, or nothing with null.</summary>
        public void Take(string name)
        {
            if (toolName == name) return;
            toolName = name;
            Puppet.Carrying = name is "axe" or "pickaxe";
            if (tool) Destroy(tool);
            tool = null;
            if (name == null) return;
            tool = Library.Spawn(name, Puppet.Hand);
            tool.transform.localRotation = name == "letter" ? Quaternion.Euler(75, 180, 0) : Quaternion.Euler(100, 0, 0);
            if (name == "letter") tool.transform.localPosition = new Vector3(-.13f, -.03f, .05f);
        }

        void OnDisable() => Shader.SetGlobalVector("_HPlayer", Vector4.zero);

        public void Face(Vector2 to)
        {
            var d = to - At;
            if (d.sqrMagnitude > 1e-4f) turn = Mathf.Atan2(d.x, d.y) * Mathf.Rad2Deg;
        }

        /// <summary>Turns to a direction in a few steps, where Turn is there at once.</summary>
        public void Aim(float degrees) => turn = degrees;

        public void Turn(float degrees)
        {
            turn = degrees;
            transform.rotation = Quaternion.Euler(0, degrees, 0);
        }

        void Update()
        {
            var app = App.It;
            var stage = app.Stage;
            var free = Control && stage != null && !Ui.It.Busy && Time.timeScale > 0;
            var move = free ? Controls.Move : Vector2.zero;
            var want = move.magnitude * (Controls.Run ? Run : Walk);
            speed = Mathf.MoveTowards(speed, want, Time.deltaTime * (want > speed ? 17 : 24));
            if (free && move.sqrMagnitude > .01f)
            {
                turn = Mathf.Atan2(move.x, move.y) * Mathf.Rad2Deg;
                var before = At;
                var after = stage.field.Move(before, move.normalized * (speed * Time.deltaTime), Size);
                var made = (after - before).magnitude / Mathf.Max(Time.deltaTime, 1e-4f);
                var p = stage.On(after);
                p.y = Mathf.Lerp(transform.position.y, p.y, 1 - Mathf.Exp(-18 * Time.deltaTime));
                transform.position = p;
                Puppet.Speed = Mathf.Min(speed, made + .8f);
            }
            else if (Control)
            {
                Puppet.Speed = 0;
                // Somebody who walks into the player pushes them aside instead of going through them.
                if (stage != null) transform.position = stage.On(stage.field.Move(At, Vector2.zero, Size));
            }
            transform.rotation = Quaternion.Slerp(transform.rotation, Quaternion.Euler(0, turn, 0), 1 - Mathf.Exp(-14 * Time.deltaTime));

            var chest = transform.position + Vector3.up * .6f;
            var wide = !app.Rig.Usual ? 0 : stage?.hole(At) ?? 1;
            hole = Mathf.MoveTowards(hole, wide, Time.deltaTime * 5);
            Shader.SetGlobalVector("_HPlayer", new Vector4(chest.x, chest.y, chest.z, hole));

            Near = null;
            if (!free)
            {
                Ui.It.NoPrompt();
                if (Ui.It.Busy) stage?.furniture?.NoGhost();
                return;
            }
            Near = Nearest(stage);
            var item = stage.furniture == null ? null : Pick();
            if (Furniture.Is(item) && Near is not { door: true })
            {
                Near = null;
                var f = stage.furniture;
                f.Ghost(item);
                var plant = Furniture.Kinds[item].sapling;
                Ui.It.Prompt(stage.On(f.GhostAt) + Vector3.up * (Furniture.Kinds[item].tall + .75f), Loc.T(!f.GhostFits ? "do.noroom" : plant ? "do.plant" : "do.place"), Loc.T("do.turn"), f.GhostFits);
                if (Controls.Use)
                {
                    if (f.GhostFits) StartCoroutine(Do(f.GhostAt, () => PutDown(f, item)));
                    else Sound.Play("tap", .6f, .7f);
                }
                return;
            }
            stage.furniture?.NoGhost();
            if (Near != null)
            {
                var at = stage.On(Near.at);
                Ui.It.Prompt(at + Vector3.up * Near.height, Near.use == null ? null : Loc.T(Near.verb), Near.lift == null ? null : Loc.T("do.lift"));
                if (Near.use != null && Controls.Use) StartCoroutine(Do(Near.at, Near.use));
                else if (Near.lift != null && Controls.Lift) StartCoroutine(Do(Near.at, Near.lift));
                return;
            }
            Ui.It.NoPrompt();
            if (item != null && Controls.Use) StartCoroutine(Do(null, () => UseItem(item)));
        }

        /// <summary>Lets the player choose on the hotbar and says what is in hand.</summary>
        string Pick()
        {
            var data = Save.Data;
            if (data.bar.Count == 0) return null;
            var slot = Controls.Slot;
            var shift = Controls.Shift;
            if (slot >= 0) Choose(slot == data.hand ? -1 : slot);
            else if (shift != 0) Choose((Mathf.Max(data.hand, shift > 0 ? -1 : 0) + shift + data.bar.Count) % data.bar.Count);
            return data.InHand;
        }

        IEnumerator PutDown(Furniture f, string item)
        {
            var at = f.GhostAt;
            f.NoGhost();
            yield return f.Down(item, at, f.GhostTurn);
            InHand();
        }

        /// <summary>What something from the bag does by itself.</summary>
        public IEnumerator UseItem(string item)
        {
            switch (item)
            {
                case "journal":
                    yield return Furniture.Note();
                    break;
                case "photo":
                    yield return App.It.Story.Remark("photo.look")();
                    break;
                case "hat":
                    Save.Data.hat = !Save.Data.hat;
                    WearHat(Save.Data.hat);
                    Sound.Play("paper");
                    break;
            }
        }

        Spot Nearest(Stage stage)
        {
            Spot best = null;
            var least = 9f;
            var forward = new Vector2(Mathf.Sin(turn * Mathf.Deg2Rad), Mathf.Cos(turn * Mathf.Deg2Rad));
            foreach (var s in stage.spots)
            {
                var d = s.at - At;
                var far = d.magnitude;
                if (far > s.reach || !s.when()) continue;
                var score = far - Vector2.Dot(d.normalized, forward) * .45f;
                if (score >= least) continue;
                least = score;
                best = s;
            }
            return best;
        }

        IEnumerator Do(Vector2? at, System.Func<IEnumerator> use)
        {
            Control = false;
            Puppet.Speed = 0;
            speed = 0;
            if (at != null) Face(at.Value);
            Ui.It.NoPrompt();
            var stage = App.It.Stage;
            yield return use();
            if (App.It.Stage == stage && !App.It.Story.Busy) Control = true;
        }
    }
}
