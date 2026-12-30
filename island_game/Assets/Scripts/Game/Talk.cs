using System.Collections.Generic;
using Heirloom.Art;
using UnityEngine;

namespace Heirloom.Game
{
    public enum Gesture { Explain, Other, Open, Heart, Shrug, Chin, Point, Wave, Bow }

    /// <summary>
    /// What a character does in a conversation: gestures and mouth shapes that follow the words while it speaks, nods and
    /// looks while it listens. Everything goes by the letters as they appear, so it stops where the sentence stops.
    /// </summary>
    public sealed class Talk
    {
        /// <summary>The moves this person likes, and how big they make them.</summary>
        public Gesture[] habits = { Gesture.Explain, Gesture.Open, Gesture.Other, Gesture.Heart };
        public float energy = 1;
        /// <summary>Who hears this person.</summary>
        public readonly List<Talk> audience = new();
        /// <summary>The one to look at.</summary>
        public Transform toward;
        public bool speaking, listening;

        Vector3? target;
        Gesture move;
        int turn;
        float moveFor, moveTime, beat, nod, tilt, surprise, quiet = 9, sinceMouth, time;
        Mouth mouth = Mouth.Flat;

        public bool Surprised => surprise > 0;

        /// <summary>The first move of a line. A place to point at makes the hand and a short look go there.</summary>
        public void Begin(Gesture? first = null, Vector3? at = null)
        {
            target = at;
            Do(first ?? habits[turn++ % habits.Length]);
            if (first != null) moveFor = 1.7f;
        }

        void Do(Gesture next)
        {
            move = next;
            moveTime = 0;
            moveFor = 1.1f + (turn * 37 % 10) * .07f;
        }

        /// <summary>Speaks a letter.</summary>
        public void Say(char c)
        {
            foreach (var a in audience) a.Hear(c);
            if (!char.IsLetter(c))
            {
                if (IsEnd(c) && moveTime > .8f) Do(habits[turn++ % habits.Length]);
                if (c == '!') beat = 1.5f;
                return;
            }
            if (quiet > .1f || beat < .15f) beat = 1;
            quiet = 0;
            if (sinceMouth < .075f) return;
            sinceMouth = 0;
            var next = char.ToLowerInvariant(c) switch
            {
                'o' or 'u' or 'w' or 'q' or 'ó' or 'ú' or 'ô' or 'û' => Mouth.Round,
                'm' or 'b' or 'p' or 'f' or 'v' => Mouth.Flat,
                'a' or 'e' or 'i' or 'y' or 'é' or 'è' or 'á' or 'í' or 'à' => Mouth.Talk,
                _ => c > 0x2e80 ? (Mouth)(1 + c % 3) : mouth == Mouth.Talk ? Mouth.Flat : Mouth.Talk,
            };
            mouth = next;
        }

        static bool IsEnd(char c) => ".!?。！？".IndexOf(c) >= 0;

        void Hear(char c)
        {
            if (c is ',' or '，' && nod <= 0) nod = .35f;
            if (c is '.' or '。') nod = .7f;
            if (c is '?' or '？') tilt = 1.3f;
            if (c is '!' or '！') { surprise = .8f; nod = .35f; }
        }

        public void Step(float dt)
        {
            time += dt;
            moveTime += dt;
            quiet += dt;
            sinceMouth += dt;
            beat = Mathf.MoveTowards(beat, 0, dt * 3.6f);
            nod -= dt;
            tilt -= dt;
            surprise -= dt;
            if (speaking && moveTime > moveFor) Do(habits[turn++ % habits.Length]);
        }

        /// <summary>The mouth of this moment: closed as soon as the words stop.</summary>
        public Mouth Lips(Mouth rest) => quiet < .13f ? mouth : rest;

        /// <summary>How far to turn the head to look at the other.</summary>
        public Vector2 Look(Transform me)
        {
            var at = target != null && speaking && move == Gesture.Point && moveTime < .8f ? target : toward ? toward.position : null;
            if (at == null) return Vector2.zero;
            var d = at.Value - me.position;
            var side = Mathf.DeltaAngle(me.eulerAngles.y, Mathf.Atan2(d.x, d.z) * Mathf.Rad2Deg);
            var down = Mathf.Clamp(-d.y * 25, -14, 14);
            // Half of the way is enough to see who somebody looks at, and keeps the face in view of the camera.
            return new Vector2(down - 5, Mathf.Clamp(side * (at == target ? .8f : .52f), -58, 58));
        }

        public void Listen(ref Puppet.Pose p)
        {
            var shift = Mathf.Sin(time * .9f);
            p.lean += 2.5f;
            p.roll += shift * 1.4f;
            p.headZ -= shift * 1.4f;
            if (nod > 0) p.headX += Mathf.Abs(Mathf.Sin(nod / .35f * Mathf.PI)) * 13;
            if (tilt > 0) p.headZ += 11;
            if (surprise > 0) { p.lift += .012f; p.lean -= 5; }
            p.armL = new Vector3(-10, 14, -9);
            p.armR = new Vector3(-10, -14, 9);
            p.elbowL = p.elbowR = -26;
        }

        static void Swap(ref Puppet.Pose p)
        {
            (p.armL, p.armR) = (new Vector3(p.armR.x, -p.armR.y, -p.armR.z), new Vector3(p.armL.x, -p.armL.y, -p.armL.z));
            (p.elbowL, p.elbowR) = (p.elbowR, p.elbowL);
        }

        public void Speak(ref Puppet.Pose p, Transform me)
        {
            var e = energy;
            var up = beat * e;
            var sway = Mathf.Sin(time * 3.1f);
            p.lean += 3 + up * 1.5f;
            p.twist += sway * 3 * e;
            p.lift += up * .009f;
            p.headX += up * 6 - 2;
            p.headZ += Mathf.Sin(time * 2.3f) * 4 * e;
            // The hand on the side of the camera does the work, because the head hides the other one.
            var far = move != Gesture.Point && Mathf.DeltaAngle(180, me.eulerAngles.y) > 8;
            if (far) Swap(ref p);
            switch (move)
            {
                case Gesture.Explain:
                    p.armR = new Vector3(-30 - up * 13, 14 + sway * 8, 16);
                    p.elbowR = -66 - up * 14;
                    break;
                case Gesture.Other:
                    p.armL = new Vector3(-30 - up * 13, -14 + sway * 8, -16);
                    p.elbowL = -66 - up * 14;
                    break;
                case Gesture.Open:
                    p.armR = new Vector3(-30 - up * 12, 26, 22 + 8 * e);
                    p.armL = new Vector3(-30 - up * 12, -26, -22 - 8 * e);
                    p.elbowR = p.elbowL = -58 - up * 12;
                    break;
                case Gesture.Heart:
                    p.armR = new Vector3(-36, -34, 4);
                    p.elbowR = -96 - up * 6;
                    p.headX += 3;
                    break;
                case Gesture.Shrug:
                {
                    var high = Mathf.Sin(Mathf.Clamp01(moveTime / .9f) * Mathf.PI);
                    p.armR = new Vector3(-16, 40, 30 + high * 14);
                    p.armL = new Vector3(-16, -40, -30 - high * 14);
                    p.elbowR = p.elbowL = -82;
                    p.lift += high * .012f;
                    p.headZ += 8;
                    break;
                }
                case Gesture.Chin:
                    p.armR = new Vector3(-52, -26, 0);
                    p.elbowR = -106 - up * 4;
                    p.armL = new Vector3(-20, 28, -4);
                    p.elbowL = -72;
                    p.headZ += 7;
                    break;
                case Gesture.Point:
                {
                    var side = 50f;
                    if (target != null)
                    {
                        var d = target.Value - me.position;
                        side = Mathf.DeltaAngle(me.eulerAngles.y, Mathf.Atan2(d.x, d.z) * Mathf.Rad2Deg);
                    }
                    var arm = new Vector3(-80 - up * 7, Mathf.Clamp(side, -100, 100), 0);
                    if (side >= 0) { p.armR = arm; p.elbowR = -7; }
                    else { p.armL = arm; p.elbowL = -7; }
                    p.twist += Mathf.Clamp(side, -40, 40) * .25f;
                    break;
                }
                case Gesture.Wave:
                    p.armR = new Vector3(-24, 0, 112 + Mathf.Sin(moveTime * 12) * 17);
                    p.elbowR = -12;
                    p.headZ += 5;
                    break;
                case Gesture.Bow:
                {
                    var low = Mathf.Sin(Mathf.Clamp01(moveTime / 1.3f) * Mathf.PI);
                    p.lean += low * 24;
                    p.headX += low * 12;
                    p.armR = new Vector3(-36, -34, 4);
                    p.elbowR = -94;
                    break;
                }
            }
            if (far) Swap(ref p);
        }
    }
}
