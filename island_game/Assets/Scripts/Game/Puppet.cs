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
        }

        Transform hips, neck, shoulderL, shoulderR, elbowL, elbowR, hipL, hipR, kneeL, kneeR;
        public Transform Hand { get; private set; }
        public Transform Hat { get; private set; }
        readonly List<GameObject> built = new();
        Material headSkin;
        Look look;
        Pose pose;
        float cycle, pace, moving, push, bank, facing, blinkAt, blinkFor, actTime;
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

        void Build()
        {
            hips = Joint("Hips", transform, 0, .33f, 0);
            neck = Joint("Neck", hips, 0, .312f, 0);
            neck.localScale = new Vector3(.82f, .92f, .86f);
            Hat = Joint("Hat", neck, 0, .47f, -.02f);
            shoulderL = Joint("ShoulderL", hips, -.146f, .268f, 0);
            shoulderR = Joint("ShoulderR", hips, .146f, .268f, 0);
            elbowL = Joint("ElbowL", shoulderL, 0, -.125f, 0);
            elbowR = Joint("ElbowR", shoulderR, 0, -.125f, 0);
            Hand = Joint("Hand", elbowR, 0, -.14f, .02f);
            hipL = Joint("HipL", hips, -.088f, 0, 0);
            hipR = Joint("HipR", hips, .088f, 0, 0);
            kneeL = Joint("KneeL", hipL, 0, -.135f, 0);
            kneeR = Joint("KneeR", hipR, 0, -.135f, 0);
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
            Put("torso_" + torso, hips, Dress, true);
            var sleeve = torso is "sweater" or "suit" ? "arm_lower_long" : "arm_lower_bare";
            Put("arm_upper", shoulderL, Dress);
            Put("arm_upper", shoulderR, Dress);
            Put(sleeve, elbowL, Dress);
            Put(sleeve, elbowR, Dress);
            var shin = torso == "dress" || Look.Bottoms[look.bottom] == "short" && torso != "overalls" ? "leg_lower_bare" : "leg_lower_long";
            Put("leg_upper", hipL, torso == "dress" ? p => p == "bottom" ? skin : Dress(p) : Dress);
            Put("leg_upper", hipR, torso == "dress" ? p => p == "bottom" ? skin : Dress(p) : Dress);
            Put(shin, kneeL, Dress);
            Put(shin, kneeR, Dress);
            foreach (var extra in look.extras ?? Array.Empty<string>()) Put(extra, extra == "scarf" ? hips : neck, Dress);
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

        const float Thigh = .135f, Shin = .195f, Hip = Thigh + Shin;

        /// <summary>
        /// Walking and running. The feet are placed first: one stands still on the ground while the body goes over it, the
        /// other swings forward, and the legs bend to reach them. The rest of the body follows the feet. This goes over the
        /// pose without smoothing, because that would flatten quick steps and leave them behind the ground.
        /// </summary>
        void Gait(float dt, ref Pose p)
        {
            var yaw = transform.eulerAngles.y;
            if (!started) { started = true; facing = yaw; }
            var spin = dt > 0 ? Mathf.Clamp(Mathf.DeltaAngle(facing, yaw) / dt, -500, 500) : 0;
            facing = yaw;
            var soon = 1 - Mathf.Exp(-9 * dt);
            push = Mathf.Lerp(push, Mathf.Clamp((Speed - pace) * 6, -9, 11), 1 - Mathf.Exp(-14 * dt));
            pace = Mathf.Lerp(pace, Speed, soon);
            moving = Mathf.MoveTowards(moving, Speed > .15f ? 1 : 0, dt * (Speed > .15f ? 9 : 6));
            var run = Mathf.SmoothStep(0, 1, (pace - 2.9f) / 1.5f);
            bank = Mathf.Lerp(bank, Mathf.Clamp(-spin * .035f, -11, 11) * (.35f + .65f * run), soon);
            if (moving <= 0)
            {
                // The next walk starts with a foot that is about to land.
                cycle = .42f;
                p.lean += push * .5f;
                return;
            }

            var steps = pace < 2.7f ? Mathf.Lerp(3.1f, 5.1f, pace / 2.7f) : Mathf.Lerp(5.1f, 6.5f, (pace - 2.7f) / 2);
            var before = cycle;
            cycle += dt * steps * .5f;
            if (Mathf.Floor(cycle * 2) > Mathf.Floor(before * 2) && Speed > .15f) Stepped?.Invoke(run);
            cycle %= 1;

            var stand = Mathf.Lerp(.56f, .36f, run);
            var reach = Mathf.Min(pace * stand / steps, Mathf.Lerp(.2f, .225f, run));
            var small = Mathf.Clamp01(pace / 2.2f);
            const float turn = Mathf.PI * 2;
            var over = Mathf.Cos(2 * turn * (cycle - stand * .5f));
            var g = p;
            // Walking is highest over the standing foot. Running sinks in there and flies in between.
            g.lift = Mathf.Lerp(-.02f + .013f * over, .012f - .036f * over, run) * small;
            Leg(cycle, stand, reach, run, small, g.lift, out g.legL.x, out g.kneeL);
            Leg((cycle + .5f) % 1, stand, reach, run, small, g.lift, out g.legR.x, out g.kneeR);
            g.legL.z = Mathf.Lerp(1, 3, run);
            g.legR.z = -g.legL.z;
            g.legL.y = g.legR.y = 0;

            // 1 when the left foot is in front, -1 when the right one is.
            var swing = Mathf.Cos(turn * (cycle - .03f)) * small;
            var side = Mathf.Cos(turn * (cycle - stand * .5f)) * small;
            var bounce = Mathf.Cos(2 * turn * (cycle - stand * .5f - .07f)) * small;
            g.twist = -swing * Mathf.Lerp(8, 13, run);
            g.roll = side * Mathf.Lerp(4.2f, 2.6f, run) + bank;
            g.lean = Mathf.Lerp(3, 14, run) * small + push + bounce * Mathf.Lerp(.6f, 2.2f, run);
            g.headY = p.headY + swing * Mathf.Lerp(1.5f, 3, run);
            g.headX = p.headX - g.lean * .72f + bounce * Mathf.Lerp(1.4f, 3.4f, run);
            g.headZ = p.headZ - (g.roll - bank) * .55f - bank * .3f + side * 1.6f;
            if (act is Act.None or Act.Think or Act.Listen)
            {
                var arm = Mathf.Lerp(31, 50, run);
                var back = Mathf.Lerp(3, 12, run);
                var open = Mathf.Lerp(13, 19, run) + (bounce + 1) * Mathf.Lerp(1.2f, 3, run);
                g.armL = new Vector3(back + swing * arm, 0, -open);
                g.armR = new Vector3(back - swing * arm, 0, open);
                g.elbowL = -Mathf.Lerp(17, 78, run) + swing * Mathf.Lerp(9, 16, run);
                g.elbowR = -Mathf.Lerp(17, 78, run) - swing * Mathf.Lerp(9, 16, run);
                if (Carrying)
                {
                    g.armR = new Vector3(-14 - swing * arm * .3f, 0, open);
                    g.elbowR = -Mathf.Lerp(64, 78, run) - bounce * 3;
                }
            }
            Blend(ref p, g, Mathf.SmoothStep(0, 1, moving));
        }

        static void Leg(float at, float stand, float reach, float run, float small, float lift, out float thigh, out float knee)
        {
            float z, up;
            if (at < stand)
            {
                z = Mathf.Lerp(reach, -reach, at / stand);
                up = 0;
            }
            else
            {
                var s = (at - stand) / (1 - stand);
                z = Mathf.Lerp(-reach, reach, Mathf.SmoothStep(0, 1, s)) - Mathf.Sin(s * Mathf.PI) * .035f * run;
                // The heel comes up early and the foot is nearly flat again when it lands.
                up = Mathf.Sin(Mathf.PI * Mathf.Pow(s, .72f)) * Mathf.Lerp(.062f, .15f, run) * small;
            }
            var down = Hip + lift - up;
            var far = Mathf.Clamp(Mathf.Sqrt(z * z + down * down), .1f, Hip * .996f);
            var bend = Mathf.Acos(Mathf.Clamp((far * far - Thigh * Thigh - Shin * Shin) / (2 * Thigh * Shin), -1, 1));
            thigh = -(Mathf.Atan2(z, down) + Mathf.Atan2(Shin * Mathf.Sin(bend), Thigh + Shin * Mathf.Cos(bend))) * Mathf.Rad2Deg;
            knee = bend * Mathf.Rad2Deg;
        }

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
        }

        void Show(in Pose pose)
        {
            hips.localPosition = new Vector3(0, .33f + pose.lift, 0);
            hips.localRotation = Quaternion.Euler(pose.lean, pose.twist, pose.roll);
            neck.localRotation = Quaternion.Euler(pose.headX, pose.headY - pose.twist * .7f, pose.headZ);
            shoulderL.localRotation = Quaternion.Euler(pose.armL);
            shoulderR.localRotation = Quaternion.Euler(pose.armR);
            elbowL.localRotation = Quaternion.Euler(pose.elbowL, 0, 0);
            elbowR.localRotation = Quaternion.Euler(pose.elbowR, 0, 0);
            var level = Quaternion.Inverse(hips.localRotation) * Quaternion.Euler(0, pose.twist * .3f, 0);
            hipL.localRotation = level * Quaternion.Euler(pose.legL);
            hipR.localRotation = level * Quaternion.Euler(pose.legR);
            kneeL.localRotation = Quaternion.Euler(pose.kneeL, 0, 0);
            kneeR.localRotation = Quaternion.Euler(pose.kneeR, 0, 0);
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
