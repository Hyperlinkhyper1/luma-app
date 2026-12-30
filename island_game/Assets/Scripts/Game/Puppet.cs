using System;
using System.Collections.Generic;
using System.Linq;
using Heirloom.Art;
using UnityEngine;

namespace Heirloom.Game
{
    public enum Act { None, Talk, Wave, Chop, Strike, Grab, Sit, Cheer, Read, Think, Open, Hold, Listen, Recoil }

    /// <summary>A character made of separate smooth parts, animated by turning its joints.</summary>
    public sealed class Puppet : MonoBehaviour
    {
        public struct Pose
        {
            public float lift, lean, twist, roll, headX, headY, headZ;
            public Vector3 armL, armR, legL, legR;
            public float elbowL, elbowR, kneeL, kneeR;
            /// <summary>The hips apart from the chest: turned, tipped and moved over the foot that stands.</summary>
            public float pelvis, tip, sway;
            /// <summary>Hands, and feet from flat on the ground: more is toes down.</summary>
            public float wristL, wristR, toeL, toeR;
            /// <summary>How much longer the legs are than usual.</summary>
            public float longL, longR;
        }

        Transform hips, chest, wristL, wristR, ankleL, ankleR, neck, shoulderL, shoulderR, elbowL, elbowR, hipL, hipR, kneeL, kneeR;
        public Transform Hand { get; private set; }
        public Transform Hat { get; private set; }
        readonly List<GameObject> built = new();
        Material headSkin;
        Look look;
        Pose pose;
        float cycle, pace, moving, facing, blinkAt, blinkFor, actTime;
        bool started;
        Act act;

        /// <summary>How fast it walks, in metres a second.</summary>
        public float Speed { get; set; }
        public Mouth Rest { get; set; } = Mouth.Smile;
        public Eyes Gaze { get; set; } = Eyes.Open;
        public Talk Talk { get; } = new();
        public bool Speaking { get => Talk.speaking; set => Talk.speaking = value; }
        public float HeadTurn { get; set; }
        /// <summary>Whether something is in the right hand, which then swings less.</summary>
        public bool Carrying { get; set; }
        /// <summary>A foot comes down. The value says how hard it runs, from 0 to 1.</summary>
        public event Action<float> Stepped;

        public Act Act
        {
            get => act;
            set
            {
                if (act == value) return;
                act = value;
                actTime = 0;
            }
        }

        /// <summary>Plays a move from its start, even when it is already playing.</summary>
        public void Play(Act value)
        {
            act = value;
            actTime = 0;
        }

        public static Puppet Make(Look look, Transform parent = null, string name = "Puppet")
        {
            var made = new GameObject(name);
            made.transform.SetParent(parent, false);
            var puppet = made.AddComponent<Puppet>();
            puppet.Build();
            puppet.Wear(look);
            return puppet;
        }

        Transform Joint(string name, Transform parent, float x, float y, float z)
        {
            var t = new GameObject(name).transform;
            t.SetParent(parent, false);
            t.localPosition = new Vector3(x, y, z);
            return t;
        }

        const float Waist = .1f, UpperArm = .125f, LowerArm = .105f, Thigh = .135f, Shin = .095f, Sole = .1f;
        static readonly Limb Trunk = new(true, new Vector3(.088f, 0, 0), new Limb.Bend(Waist, .11f));
        static readonly Limb Arm = new(false, null, new Limb.Bend(-UpperArm, .055f), new Limb.Bend(-UpperArm - LowerArm, .016f));
        static readonly Limb LegShape = new(false, null, new Limb.Bend(-Thigh, .05f), new Limb.Bend(-Thigh - Shin, .014f));

        void Build()
        {
            hips = Joint("Hips", transform, 0, .33f, 0);
            chest = Joint("Chest", hips, 0, Waist, 0);
            neck = Joint("Neck", chest, 0, .312f - Waist, 0);
            neck.localScale = new Vector3(.82f, .92f, .86f);
            Hat = Joint("Hat", neck, 0, .47f, -.02f);
            shoulderL = Joint("ShoulderL", chest, -.146f, .268f - Waist, 0);
            shoulderR = Joint("ShoulderR", chest, .146f, .268f - Waist, 0);
            elbowL = Joint("ElbowL", shoulderL, 0, -UpperArm, 0);
            elbowR = Joint("ElbowR", shoulderR, 0, -UpperArm, 0);
            wristL = Joint("WristL", elbowL, 0, -LowerArm, 0);
            wristR = Joint("WristR", elbowR, 0, -LowerArm, 0);
            Hand = Joint("Hand", wristR, 0, LowerArm - .14f, .02f);
            hipL = Joint("HipL", hips, -.088f, 0, 0);
            hipR = Joint("HipR", hips, .088f, 0, 0);
            kneeL = Joint("KneeL", hipL, 0, -Thigh, 0);
            kneeR = Joint("KneeR", hipR, 0, -Thigh, 0);
            ankleL = Joint("AnkleL", kneeL, 0, -Shin, 0);
            ankleR = Joint("AnkleR", kneeR, 0, -Shin, 0);
            blinkAt = 1 + UnityEngine.Random.value * 3;
        }

        public void Wear(Look value)
        {
            look = value;
            foreach (var b in built) DestroyImmediate(b);
            built.Clear();
            var skin = Tint("skin", Look.Skins[look.skin]);
            headSkin = Tint("skin", Look.Skins[look.skin]);
            headSkin.SetFloat("_Face", 1);
            headSkin.SetVector("_FaceRect", Faces.Rect);
            var nose = Tint("nose", Look.Skins[look.skin]);
            var hair = Tint("hair", Look.HairColors[look.hairColor]);
            var suit = look.top >= Look.Tops.Length;
            var top = Tint(suit ? "cloth" : Look.Patterns[look.topPattern], Look.Cloths[look.topColor]);
            var bottom = Tint("cloth", Look.Cloths[look.bottomColor]);
            var shoe = Tint("shoe", Look.Cloths[look.shoes]);
            Material Dress(string part) => part switch
            {
                "skin" => skin,
                "nose" => nose,
                "strands" or "hair" => hair,
                "top" => top,
                "bottom" => bottom,
                "shoe" => shoe,
                _ => null,
            };

            Put("head", neck, part => part == "skin" ? headSkin : Dress(part), true);
            Put("hair_" + look.hair + (covered || (look.extras ?? Array.Empty<string>()).Any(e => e is "bowler" || e.EndsWith("_cap")) ? "_hat" : ""), neck, Dress, true);
            var torso = suit ? "suit" : Look.Tops[look.top];
            built.Add(Trunk.Spawn("torso_" + torso, 0, new[] { hips, chest, hipL, hipR }, Dress));
            var sleeve = torso is "sweater" or "suit" ? "arm_lower_long" : "arm_lower_bare";
            foreach (var arm in new[] { new[] { shoulderL, elbowL, wristL }, new[] { shoulderR, elbowR, wristR } })
            {
                built.Add(Arm.Spawn("arm_upper", 0, arm, Dress));
                built.Add(Arm.Spawn(sleeve, -UpperArm, arm, Dress));
            }
            var shin = torso == "dress" || Look.Bottoms[look.bottom] == "short" && torso != "overalls" ? "leg_lower_bare" : "leg_lower_long";
            foreach (var leg in new[] { new[] { hipL, kneeL, ankleL }, new[] { hipR, kneeR, ankleR } })
            {
                built.Add(LegShape.Spawn("leg_upper", 0, leg, torso == "dress" ? part => part == "bottom" ? skin : Dress(part) : Dress));
                built.Add(LegShape.Spawn(shin, -Thigh, leg, Dress));
            }
            foreach (var extra in look.extras ?? Array.Empty<string>()) Put(extra, extra == "scarf" ? chest : neck, Dress);
            Paint(Eyes.Open, Rest);
        }

        /// <summary>Hides the hair that would stick through a hat.</summary>
        public void Cover(bool hat)
        {
            if (covered == hat) return;
            covered = hat;
            Wear(look);
        }

        bool covered;

        static Material Tint(string name, string hex) => Materials.Make(name, Blob.Hex(hex));

        void Put(string model, Transform joint, Func<string, Material> dress, bool keepHair = false)
        {
            if (!keepHair && model == "hair") return;
            built.Add(Library.Spawn(model, joint, dress: dress));
        }

        void Paint(Eyes eyes, Mouth mouth)
        {
            if (!headSkin) return;
            var face = Faces.Get(look.eyes, Blob.Hex(Look.EyeColors[look.eyeColor]), Blob.Hex(Look.HairColors[look.hairColor]), eyes, mouth);
            if (headSkin.GetTexture("_FaceTex") != face) headSkin.SetTexture("_FaceTex", face);
        }

        void Update() => Step(Time.deltaTime);

        /// <summary>Moves the animation on. The contact sheets call this without a running game.</summary>
        public void Step(float dt)
        {
            if (!hips) return;
            actTime += dt;
            Talk.Step(dt);
            var target = Target();
            var k = act is Act.Chop or Act.Strike ? 1 - Mathf.Exp(-26 * dt) : act is Act.Talk or Act.Listen ? 1 - Mathf.Exp(-9 * dt) : 1 - Mathf.Exp(-13 * dt);
            Blend(ref pose, target, k);
            var shown = pose;
            Gait(dt, ref shown);
            Show(shown);
            Face(dt);
        }

        Pose Target()
        {
            var t = Time.time;
            var p = new Pose();
            var breath = Mathf.Sin(t * 2.1f + GetHashCode() % 7);
            p.lift = breath * .004f - .003f;
            p.armL = new Vector3(2, 0, -15 - breath * 1.6f);
            p.armR = new Vector3(Carrying ? -16 : 2, 0, 15 + breath * 1.6f);
            p.elbowL = -9;
            p.elbowR = Carrying ? -62 : -9;
            p.headX = breath * 1.1f;
            // Standing, the weight goes slowly from one leg to the other.
            var rest = Mathf.Sin(t * .8f + GetHashCode() % 5);
            p.sway = rest * .009f;
            p.tip = -rest * 1.6f;
            p.roll = rest * 1.1f;
            p.headZ = -rest * 1.2f;
            var look = Talk.Look(transform);
            p.headX += look.x;
            p.headY += HeadTurn + look.y;
            var a = actTime;
            switch (act)
            {
                case Act.Talk:
                    if (Speaking) Talk.Speak(ref p, transform);
                    else Talk.Listen(ref p);
                    break;
                case Act.Listen:
                    Talk.Listen(ref p);
                    break;
                case Act.Wave:
                    p.armR = new Vector3(-24, 0, 112 + Mathf.Sin(a * 11) * 17);
                    p.elbowR = -12;
                    p.headZ += 6;
                    break;
                case Act.Chop:
                case Act.Strike:
                {
                    var over = act == Act.Strike;
                    var up = a < .24f;
                    var back = up ? Soft.Step(0, 1, a / .2f) : 1 - Soft.Step(0, 1, (a - .24f) / .09f);
                    var end = Soft.Step(0, 1, (a - .42f) / .2f);
                    p.armR = Vector3.Lerp(Vector3.Lerp(new Vector3(over ? -52 : -62, over ? 0 : -46, 6), new Vector3(over ? -172 : -96, over ? 0 : 62, 10), back), p.armR, end);
                    p.armL = Vector3.Lerp(Vector3.Lerp(new Vector3(over ? -52 : -66, over ? 0 : -10, 14), new Vector3(over ? -160 : -84, over ? 0 : 58, 8), back), p.armL, end);
                    p.elbowR = Mathf.Lerp(Mathf.Lerp(-10, -52, back), p.elbowR, end);
                    p.elbowL = Mathf.Lerp(Mathf.Lerp(-16, -58, back), p.elbowL, end);
                    p.twist = Mathf.Lerp(over ? 0 : Mathf.Lerp(-30, 38, back), 0, end);
                    p.lean = Mathf.Lerp(over ? Mathf.Lerp(26, -12, back) : Mathf.Lerp(12, -2, back), 0, end);
                    p.lift -= (1 - back) * (1 - end) * .025f;
                    p.legL.x = Mathf.Lerp(-16, 0, end);
                    p.legR.x = Mathf.Lerp(14, 0, end);
                    break;
                }
                case Act.Grab:
                {
                    var d = Mathf.Sin(Mathf.Clamp01(a / .55f) * Mathf.PI);
                    p.lean = 52 * d;
                    p.lift -= .085f * d;
                    p.legL.x = p.legR.x = -64 * d;
                    p.kneeL = p.kneeR = 84 * d;
                    p.armR = new Vector3(-74 * d, 0, 6);
                    p.armL = new Vector3(-36 * d, 0, -10);
                    p.elbowR = -10;
                    p.headX = -18 * d;
                    break;
                }
                case Act.Recoil:
                {
                    var k = Mathf.Exp(-a * 5);
                    var shiver = Mathf.Sin(a * 62) * k;
                    p.lean = -17 * k + shiver * 2;
                    p.armR = Vector3.Lerp(p.armR, new Vector3(-118 + shiver * 9, 0, 16), k);
                    p.armL = Vector3.Lerp(p.armL, new Vector3(-100 + shiver * 9, 0, -14), k);
                    p.elbowR = p.elbowL = -30 * k - 9;
                    p.headX = 9 * k;
                    p.headZ = shiver * 5;
                    p.legR.x = 18 * k;
                    p.legL.x = -8 * k;
                    break;
                }
                case Act.Sit:
                    p.legL = new Vector3(-84, -7, 0);
                    p.legR = new Vector3(-84, 7, 0);
                    p.kneeL = p.kneeR = 74;
                    p.lift = -.0f;
                    p.lean = -3;
                    p.armL = new Vector3(-26, 0, -8);
                    p.armR = new Vector3(-26, 0, 8);
                    p.elbowL = p.elbowR = -30;
                    break;
                case Act.Cheer:
                {
                    var hop = Mathf.Abs(Mathf.Sin(a * 7.5f));
                    p.lift = hop * .1f;
                    p.armL = new Vector3(-10, 0, -152 + hop * 14);
                    p.armR = new Vector3(-10, 0, 152 - hop * 14);
                    p.elbowL = p.elbowR = -18;
                    p.headX = -10;
                    p.kneeL = p.kneeR = (1 - hop) * 22;
                    break;
                }
                case Act.Read:
                    p.armL = new Vector3(-58, 22, -4);
                    p.armR = new Vector3(-58, -22, 4);
                    p.elbowL = p.elbowR = -48;
                    p.headX = 17 + Mathf.Sin(a * 1.4f) * 2;
                    p.headY = Mathf.Sin(a * 2.2f) * 5;
                    break;
                case Act.Hold:
                    p.armR = new Vector3(-104, -8, 4);
                    p.armL = new Vector3(-104, 8, -4);
                    p.elbowR = p.elbowL = -28;
                    p.headX = -9;
                    break;
                case Act.Think:
                    p.armR = new Vector3(-52, -26, 0);
                    p.elbowR = -108;
                    p.armL = new Vector3(-20, 28, -4);
                    p.elbowL = -72;
                    p.headZ = 9 + Mathf.Sin(a * 1.6f) * 3;
                    break;
                case Act.Open:
                {
                    var d = Soft.Step(0, 1, Mathf.Clamp01(a / .4f));
                    p.lean = 26 * d;
                    p.armL = new Vector3(-74 * d, 8, -4);
                    p.armR = new Vector3(-74 * d, -8, 4);
                    p.kneeL = p.kneeR = 26 * d;
                    p.legL.x = p.legR.x = -24 * d;
                    p.lift -= .02f * d;
                    break;
                }
            }
            return p;
        }

        /// <summary>Something loose that is pulled along, shoots past where it should be and swings back.</summary>
        struct Spring
        {
            public float at, speed;

            public void Step(float to, float quick, float damp, float dt)
            {
                for (var left = dt; left > 0; left -= .012f)
                {
                    var d = Mathf.Min(left, .012f);
                    speed += ((to - at) * quick * quick - 2 * damp * quick * speed) * d;
                    at += speed * d;
                }
            }
        }

        Spring push, bank, trail;

        /// <summary>
        /// Walking and running. The feet are placed first: a heel comes down, the foot stands while the body goes over it and
        /// then rolls off its toes. The rest follows like a chain, each part a little later than the one before it: hips,
        /// chest, upper arms, lower arms, hands. This goes over the pose without smoothing, because that would flatten quick
        /// steps and leave them behind the ground.
        /// </summary>
        void Gait(float dt, ref Pose p)
        {
            var yaw = transform.eulerAngles.y;
            if (!started) { started = true; facing = yaw; }
            var spin = dt > 0 ? Mathf.Clamp(Mathf.DeltaAngle(facing, yaw) / dt, -500, 500) : 0;
            facing = yaw;
            var before = pace;
            pace = Mathf.Lerp(pace, Speed, 1 - Mathf.Exp(-9 * dt));
            var gain = dt > 0 ? (pace - before) / dt : 0;
            moving = Mathf.MoveTowards(moving, Speed > .15f ? 1 : 0, dt * (Speed > .15f ? 8 : 4.5f));
            var run = Mathf.SmoothStep(0, 1, (pace - 2.8f) / 1.4f);
            push.Step(Mathf.Clamp(gain * .55f, -11, 11), 15, .5f, dt);
            bank.Step(Mathf.Clamp(-spin * .04f, -13, 13) * (.4f + .6f * run), 13, .55f, dt);
            trail.Step(Mathf.Clamp(-spin * .06f, -20, 20), 10, .4f, dt);
            if (moving <= 0) cycle = .42f;

            var steps = pace < Walking ? Mathf.Lerp(2.8f, 4.6f, pace / Walking) : Mathf.Lerp(4.6f, 5.6f, (pace - Walking) / (Running - Walking));
            var last = cycle;
            cycle += dt * steps * .5f;
            if (Mathf.Floor(cycle * 2) > Mathf.Floor(last * 2) && Speed > .15f) Stepped?.Invoke(run);
            cycle %= 1;

            var small = Mathf.Clamp01(pace / 2.1f);
            float Wave(float late) => Mathf.Cos(Mathf.PI * 2 * (cycle - late)) * small;
            var stand = Mathf.Lerp(.58f, .38f, run);
            var reach = Mathf.Min(pace * stand / steps, Mathf.Lerp(.15f, .165f, run));
            var over = Mathf.Cos(Mathf.PI * 4 * (cycle - stand * .5f));
            var side = Wave(stand * .5f);
            var g = p;
            g.lift = Mathf.Lerp(-.022f + .004f * over, -.014f - .01f * over, run) * small;
            g.sway = -side * Mathf.Lerp(.017f, .01f, run);
            Leg(cycle, stand, reach, run, small, g.lift, out g.legL.x, out g.kneeL, out g.toeL, out g.longL);
            Leg((cycle + .5f) % 1, stand, reach, run, small, g.lift, out g.legR.x, out g.kneeR, out g.toeR, out g.longR);
            // The feet stay on their own line while the hips go from side to side.
            var line = Mathf.Atan2(g.sway, Thigh + Shin) * Mathf.Rad2Deg;
            g.legL = new Vector3(g.legL.x, 0, -line + Mathf.Lerp(1, 3.5f, run));
            g.legR = new Vector3(g.legR.x, 0, -line - Mathf.Lerp(1, 3.5f, run));

            // Wave is 1 when the left foot is in front and -1 when the right one is.
            g.pelvis = Wave(.02f) * Mathf.Lerp(9, 12, run);
            g.tip = -side * Mathf.Lerp(5, 3.5f, run) + bank.at * .5f;
            g.twist = -Wave(.06f) * Mathf.Lerp(11, 17, run);
            g.roll = Wave(stand * .5f + .05f) * Mathf.Lerp(3.2f, 2, run) + bank.at;
            g.lean = Mathf.Lerp(2.5f, 15, run) * small + push.at;
            g.headX = p.headX - g.lean * .7f + push.at * .5f;
            g.headY = p.headY - Wave(.12f) * Mathf.Lerp(2, 3.5f, run) - trail.at * .35f;
            g.headZ = p.headZ - (g.roll - bank.at) * .5f + Wave(stand * .5f + .14f) * 1.4f + trail.at * .25f;
            if (act is Act.None or Act.Think or Act.Listen)
            {
                Swing(1, Wave(.05f), Wave(.13f), Wave(.22f), run, small, ref g.armL, ref g.elbowL, ref g.wristL);
                Swing(-1, -Wave(.05f), -Wave(.13f), -Wave(.22f), run, small, ref g.armR, ref g.elbowR, ref g.wristR);
                if (Carrying)
                {
                    var arm = g.armR;
                    g.armR = new Vector3(Mathf.Lerp(arm.x, -14, .72f), 0, arm.z);
                    g.elbowR = -Mathf.Lerp(62, 76, run) + Wave(.13f) * 5;
                    g.wristR = Wave(.22f) * 4;
                }
            }
            Blend(ref p, g, Mathf.SmoothStep(0, 1, moving));
            // What is left of a stop or a turn also moves somebody who stands still already.
            if (moving < 1)
            {
                var still = 1 - Mathf.SmoothStep(0, 1, moving);
                p.lean += push.at * .8f * still;
                p.headX -= push.at * .5f * still;
                p.headY -= trail.at * .3f * still;
                p.armL.x += push.at * 1.6f * still;
                p.armR.x += Carrying ? 0 : push.at * 1.6f * still;
            }
        }

        /// <summary>
        /// One arm. It swings further back than forward and comes inward in front. The lower arm and the hand are later, so
        /// that they trail behind and whip after. The leg on this side is in front when leg is 1, so the arm is then behind.
        /// </summary>
        void Swing(int left, float leg, float lower, float hand, float run, float small, ref Vector3 arm, ref float elbow, ref float wrist)
        {
            var front = -leg;
            var x = Mathf.Lerp(6, 14, run) * small - front * (front > 0 ? Mathf.Lerp(30, 44, run) : Mathf.Lerp(36, 52, run)) + push.at * 1.8f;
            var inward = Mathf.Max(0, front) * Mathf.Lerp(12, 26, run);
            var open = Mathf.Lerp(15, 20, run) + Mathf.Max(0, -front) * Mathf.Lerp(2, 7, run) + Mathf.Abs(trail.at) * .7f;
            arm = new Vector3(x, left * inward, -left * open);
            elbow = -(Mathf.Lerp(20, 66, run) - lower * Mathf.Lerp(15, 24, run)) * Mathf.Lerp(.5f, 1, small);
            wrist = hand * Mathf.Lerp(16, 22, run);
        }

        /// <summary>
        /// One leg. The ankle hangs on the part of the foot that touches the ground: the heel when it lands, the ball of the
        /// foot when it leaves. The legs are so short that they may stretch a little.
        /// </summary>
        static void Leg(float at, float stand, float reach, float run, float small, float lift, out float thigh, out float knee, out float toe, out float longer)
        {
            var land = Mathf.Lerp(24, 9, run) * small;
            var off = Mathf.Lerp(40, 58, run) * small;
            float z, up, heel;
            if (at < stand)
            {
                var s = at / stand;
                z = Mathf.Lerp(reach, -reach, s);
                up = 0;
                toe = s < .22f ? -land * (1 - Mathf.SmoothStep(0, 1, s / .22f)) : off * Mathf.SmoothStep(0, 1, (s - .45f) / .55f);
                heel = toe < 0 ? 1 : 0;
            }
            else
            {
                var s = (at - stand) / (1 - stand);
                z = Mathf.Lerp(-reach, reach, Mathf.SmoothStep(0, 1, s)) - Mathf.Sin(s * Mathf.PI) * .04f * run;
                up = Mathf.Sin(Mathf.PI * Mathf.Pow(s, .7f)) * Mathf.Lerp(.05f, .115f, run) * small;
                toe = Mathf.Lerp(off, -land, Mathf.SmoothStep(0, 1, s * 1.08f)) + Mathf.Sin(Mathf.PI * Mathf.Sqrt(s)) * 16 * small;
                heel = Mathf.SmoothStep(0, 1, s);
            }
            var c = Mathf.Cos(toe * Mathf.Deg2Rad);
            var n = Mathf.Sin(toe * Mathf.Deg2Rad);
            const float ball = .06f, back = .05f;
            z += Mathf.Lerp(ball - ball * c + Sole * n, -back + back * c + Sole * n, heel);
            up += Mathf.Lerp(Sole * c + ball * n, Sole * c - back * n, heel);
            var down = Thigh + Shin + Sole + lift - up;
            var far = Mathf.Sqrt(z * z + down * down);
            const float full = Thigh + Shin;
            longer = Mathf.Clamp(far / (full * .985f) - 1, 0, .16f);
            var one = Thigh * (1 + longer);
            var two = Shin * (1 + longer);
            far = Mathf.Clamp(far, Mathf.Abs(one - two) + .02f, (one + two) * .995f);
            var bend = Mathf.Acos(Mathf.Clamp((far * far - one * one - two * two) / (2 * one * two), -1, 1));
            thigh = -(Mathf.Atan2(z, down) + Mathf.Atan2(two * Mathf.Sin(bend), one + two * Mathf.Cos(bend))) * Mathf.Rad2Deg;
            knee = bend * Mathf.Rad2Deg;
        }

        public const float Walking = 2.5f, Running = 4.5f;

        static void Blend(ref Pose a, in Pose b, float k)
        {
            a.lift = Mathf.Lerp(a.lift, b.lift, k);
            a.lean = Mathf.Lerp(a.lean, b.lean, k);
            a.twist = Mathf.Lerp(a.twist, b.twist, k);
            a.roll = Mathf.Lerp(a.roll, b.roll, k);
            a.headX = Mathf.Lerp(a.headX, b.headX, k);
            a.headY = Mathf.Lerp(a.headY, b.headY, k);
            a.headZ = Mathf.Lerp(a.headZ, b.headZ, k);
            a.armL = Vector3.Lerp(a.armL, b.armL, k);
            a.armR = Vector3.Lerp(a.armR, b.armR, k);
            a.legL = Vector3.Lerp(a.legL, b.legL, k);
            a.legR = Vector3.Lerp(a.legR, b.legR, k);
            a.elbowL = Mathf.Lerp(a.elbowL, b.elbowL, k);
            a.elbowR = Mathf.Lerp(a.elbowR, b.elbowR, k);
            a.kneeL = Mathf.Lerp(a.kneeL, b.kneeL, k);
            a.kneeR = Mathf.Lerp(a.kneeR, b.kneeR, k);
            a.pelvis = Mathf.Lerp(a.pelvis, b.pelvis, k);
            a.tip = Mathf.Lerp(a.tip, b.tip, k);
            a.sway = Mathf.Lerp(a.sway, b.sway, k);
            a.wristL = Mathf.Lerp(a.wristL, b.wristL, k);
            a.wristR = Mathf.Lerp(a.wristR, b.wristR, k);
            a.toeL = Mathf.Lerp(a.toeL, b.toeL, k);
            a.toeR = Mathf.Lerp(a.toeR, b.toeR, k);
            a.longL = Mathf.Lerp(a.longL, b.longL, k);
            a.longR = Mathf.Lerp(a.longR, b.longR, k);
        }

        void Show(in Pose pose)
        {
            hips.localPosition = new Vector3(pose.sway, .33f + pose.lift, 0);
            // The hips take a part of every bend and the chest the rest, so that the back curves.
            var low = Quaternion.Euler(pose.lean * .4f, pose.twist * .25f + pose.pelvis, pose.roll * .3f + pose.tip);
            hips.localRotation = low;
            chest.localRotation = Quaternion.Inverse(low) * Quaternion.Euler(pose.lean, pose.twist, pose.roll);
            neck.localRotation = Quaternion.Euler(pose.headX, pose.headY - pose.twist * .7f, pose.headZ);
            shoulderL.localRotation = Quaternion.Euler(pose.armL);
            shoulderR.localRotation = Quaternion.Euler(pose.armR);
            elbowL.localRotation = Quaternion.Euler(pose.elbowL, 0, 0);
            elbowR.localRotation = Quaternion.Euler(pose.elbowR, 0, 0);
            wristL.localRotation = Quaternion.Euler(pose.wristL, 0, 0);
            wristR.localRotation = Quaternion.Euler(pose.wristR, 0, 0);
            var level = Quaternion.Inverse(low) * Quaternion.Euler(0, pose.twist * .2f, 0);
            hipL.localRotation = level * Quaternion.Euler(pose.legL);
            hipR.localRotation = level * Quaternion.Euler(pose.legR);
            Below(kneeL, ankleL, pose.legL.x, pose.kneeL, pose.toeL, pose.longL);
            Below(kneeR, ankleR, pose.legR.x, pose.kneeR, pose.toeR, pose.longR);
        }

        static void Below(Transform knee, Transform ankle, float leg, float bend, float toe, float longer)
        {
            knee.localPosition = new Vector3(0, -Thigh * (1 + longer), 0);
            knee.localRotation = Quaternion.Euler(bend, 0, 0);
            ankle.localPosition = new Vector3(0, -Shin * (1 + longer), 0);
            // Feet are flat on the ground unless they roll.
            ankle.localRotation = Quaternion.Euler(toe - leg - bend, 0, 0);
        }

        void Face(float dt)
        {
            blinkAt -= dt;
            if (blinkAt < 0)
            {
                blinkFor = .12f;
                blinkAt = 2 + UnityEngine.Random.value * 3.5f;
            }
            blinkFor -= dt;
            var eyes = blinkFor > 0 && Gaze != Eyes.Happy ? Eyes.Shut : Gaze;
            if (Talk.Surprised && eyes == Eyes.Open) eyes = Eyes.Wide;
            Paint(eyes, Talk.Lips(Rest));
        }
    }
}
