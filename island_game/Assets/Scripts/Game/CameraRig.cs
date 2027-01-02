using System;
using Heirloom.Art;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

namespace Heirloom.Game
{
    /// <summary>
    /// The camera. While playing it looks down at 45 degrees, always from the same side. Scenes in the story can
    /// take it over with a shot of their own.
    /// </summary>
    public sealed class CameraRig : MonoBehaviour
    {
        public const float Pitch = 45;
        const float Lens = 28;

        public Camera Camera { get; private set; }
        Transform target;
        Func<Vector3> point;
        Func<(Vector3 from, Vector3 to, float lens)> shot;
        Rect view;
        float distance = 12, wanted = 12, pitch = Pitch, tilt = Pitch, shake;
        Vector3 at;

        public static CameraRig Make()
        {
            var made = new GameObject("Camera");
            DontDestroyOnLoad(made);
            var rig = made.AddComponent<CameraRig>();
            rig.Camera = made.AddComponent<Camera>();
            made.AddComponent<AudioListener>();
            rig.Camera.fieldOfView = Lens;
            rig.Camera.nearClipPlane = .2f;
            rig.Camera.farClipPlane = 420;
            rig.Camera.clearFlags = CameraClearFlags.SolidColor;
            var extra = rig.Camera.GetUniversalAdditionalCameraData();
            extra.renderPostProcessing = true;
            extra.antialiasing = AntialiasingMode.None;
            var volume = made.AddComponent<Volume>();
            volume.isGlobal = true;
            var profile = volume.profile = ScriptableObject.CreateInstance<VolumeProfile>();
            var tone = profile.Add<Tonemapping>();
            tone.mode.Override(TonemappingMode.ACES);
            var bloom = profile.Add<Bloom>();
            bloom.intensity.Override(.24f);
            bloom.threshold.Override(1.04f);
            bloom.scatter.Override(.66f);
            var wb = profile.Add<WhiteBalance>();
            wb.temperature.Override(4.5f);
            wb.tint.Override(2f);
            var color = profile.Add<ColorAdjustments>();
            color.postExposure.Override(.16f);
            color.saturation.Override(2f);
            color.contrast.Override(1f);
            var edge = profile.Add<Vignette>();
            edge.intensity.Override(.13f);
            edge.smoothness.Override(.68f);
            edge.color.Override(Blob.Hex("#2e2c36"));
            return rig;
        }

        public void Sky(string hex) => Camera.backgroundColor = Blob.Hex(hex);

        public void Follow(Transform who, Stage stage)
        {
            target = who;
            point = null;
            shot = null;
            view = stage.view;
            wanted = stage.distance;
            tilt = Pitch;
        }

        /// <summary>Looks at a place from the usual side, for instance between two people who talk.</summary>
        public void Look(Func<Vector3> where, float far, float down = Pitch)
        {
            shot = null;
            point = where;
            wanted = far;
            tilt = down;
        }

        /// <summary>Whether it looks from its usual place, above and in front.</summary>
        public bool Usual => shot == null;

        public void Shot(Func<(Vector3 from, Vector3 to, float lens)> made) => shot = made;

        public void Shake(float amount) => shake = Mathf.Max(shake, amount);

        /// <summary>Goes where it should be at once instead of gliding there.</summary>
        public void Snap()
        {
            distance = wanted;
            pitch = tilt;
            at = Aim();
            Place(1);
        }

        Vector3 Aim()
        {
            if (point != null) return point();
            if (!target) return at;
            var p = target.position + Vector3.up * .55f;
            p.x = Mathf.Clamp(p.x, view.xMin, view.xMax);
            p.z = Mathf.Clamp(p.z, view.yMin, view.yMax);
            return p;
        }

        void LateUpdate() => Place(Time.deltaTime);

        void Place(float dt)
        {
            if (shot != null)
            {
                var (from, to, lens) = shot();
                transform.position = from;
                transform.LookAt(to);
                Camera.fieldOfView = lens;
            }
            else
            {
                Camera.fieldOfView = Lens;
                distance = Mathf.Lerp(distance, wanted, 1 - Mathf.Exp(-3.2f * dt));
                at = Vector3.Lerp(at, Aim(), 1 - Mathf.Exp(-6.5f * dt));
                pitch = Mathf.Lerp(pitch, tilt, 1 - Mathf.Exp(-3.2f * dt));
                var turn = Quaternion.Euler(pitch, 0, 0);
                transform.SetPositionAndRotation(at - turn * Vector3.forward * distance, turn);
            }
            shake = Mathf.MoveTowards(shake, 0, dt * .5f);
            if (shake > 0) transform.position += new Vector3(Mathf.Sin(Time.time * 71), Mathf.Sin(Time.time * 83 + 1), 0) * shake * .22f;
        }
    }
}
