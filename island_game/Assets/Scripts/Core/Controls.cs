using UnityEngine;
using UnityEngine.InputSystem;

namespace Heirloom.Core
{
    /// <summary>What the player is pressing, on a keyboard, a mouse or a controller.</summary>
    public static class Controls
    {
        /// <summary>Set by the self-playing test, which has no keyboard.</summary>
        public static Vector2? steer;
        public static bool press;

        public static bool Pad { get; private set; }

        public static void Watch()
        {
            var pad = Gamepad.current;
            if (pad != null && (pad.leftStick.ReadValue().sqrMagnitude > .1f || pad.buttonSouth.isPressed || pad.dpad.ReadValue().sqrMagnitude > .1f)) Pad = true;
            if (Keyboard.current != null && Keyboard.current.anyKey.isPressed || Mouse.current != null && Mouse.current.leftButton.isPressed) Pad = false;
        }

        public static Vector2 Move
        {
            get
            {
                if (steer.HasValue) return Vector2.ClampMagnitude(steer.Value, 1);
                var v = Vector2.zero;
                var k = Keyboard.current;
                if (k != null)
                {
                    if (k.wKey.isPressed || k.upArrowKey.isPressed) v.y += 1;
                    if (k.sKey.isPressed || k.downArrowKey.isPressed) v.y -= 1;
                    if (k.dKey.isPressed || k.rightArrowKey.isPressed) v.x += 1;
                    if (k.aKey.isPressed || k.leftArrowKey.isPressed) v.x -= 1;
                }
                if (Gamepad.current != null)
                {
                    v += Gamepad.current.leftStick.ReadValue();
                    v += Gamepad.current.dpad.ReadValue();
                }
                return Vector2.ClampMagnitude(v, 1);
            }
        }

        public static bool Run => steer.HasValue || Keyboard.current != null && Keyboard.current.leftShiftKey.isPressed || Gamepad.current != null && (Gamepad.current.buttonWest.isPressed || Gamepad.current.rightTrigger.isPressed);

        public static bool Use
        {
            get
            {
                if (press) { press = false; return true; }
                var k = Keyboard.current;
                return k != null && (k.fKey.wasPressedThisFrame || k.spaceKey.wasPressedThisFrame || k.enterKey.wasPressedThisFrame)
                    || Gamepad.current != null && Gamepad.current.buttonSouth.wasPressedThisFrame;
            }
        }

        /// <summary>Set by the self-playing test.</summary>
        public static bool lift, turn;

        static bool Once(ref bool flag)
        {
            if (!flag) return false;
            flag = false;
            return true;
        }

        /// <summary>Picks furniture up.</summary>
        public static bool Lift => Once(ref lift) || Keyboard.current != null && Keyboard.current.rKey.wasPressedThisFrame || Gamepad.current != null && Gamepad.current.buttonEast.wasPressedThisFrame;

        /// <summary>Turns what is about to be put down.</summary>
        public static bool Turn => Once(ref turn) || Keyboard.current != null && Keyboard.current.rKey.wasPressedThisFrame || Gamepad.current != null && Gamepad.current.buttonEast.wasPressedThisFrame;

        /// <summary>The place on the hotbar whose number is pressed, or -1.</summary>
        public static int Slot
        {
            get
            {
                var k = Keyboard.current;
                if (k == null) return -1;
                for (var i = 0; i < 8; i++) if (k[Key.Digit1 + i].wasPressedThisFrame || k[Key.Numpad1 + i].wasPressedThisFrame) return i;
                return -1;
            }
        }

        /// <summary>One place further on the hotbar, or back.</summary>
        public static int Shift
        {
            get
            {
                var pad = Gamepad.current;
                if (pad != null && pad.rightShoulder.wasPressedThisFrame) return 1;
                if (pad != null && pad.leftShoulder.wasPressedThisFrame) return -1;
                var wheel = Mouse.current != null ? Mouse.current.scroll.ReadValue().y : 0;
                return wheel > .01f ? -1 : wheel < -.01f ? 1 : 0;
            }
        }

        public static bool UseHeld
        {
            get
            {
                var k = Keyboard.current;
                return k != null && (k.fKey.isPressed || k.spaceKey.isPressed) || Gamepad.current != null && Gamepad.current.buttonSouth.isPressed;
            }
        }

        /// <summary>Goes on in a conversation. A click counts too.</summary>
        public static bool Next => Use || Mouse.current != null && Mouse.current.leftButton.wasPressedThisFrame;

        public static bool Bag => Keyboard.current != null && (Keyboard.current.eKey.wasPressedThisFrame || Keyboard.current.iKey.wasPressedThisFrame || Keyboard.current.tabKey.wasPressedThisFrame)
            || Gamepad.current != null && Gamepad.current.buttonNorth.wasPressedThisFrame;

        public static bool Pause => Keyboard.current != null && Keyboard.current.escapeKey.wasPressedThisFrame
            || Gamepad.current != null && Gamepad.current.startButton.wasPressedThisFrame;

        public static bool Back => Pause || Gamepad.current != null && Gamepad.current.buttonEast.wasPressedThisFrame;

        public static string UseName => Pad ? "A" : "F";
        public static string LiftName => Pad ? "B" : "R";
        public static string BagName => Pad ? "Y" : "E";
    }
}
