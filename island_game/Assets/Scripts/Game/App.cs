using System;
using System.Collections;
using System.Linq;
using Heirloom.Art;
using Heirloom.Audio;
using Heirloom.Core;
using Heirloom.UI;
using UnityEngine;

namespace Heirloom.Game
{
    /// <summary>Starts the game and holds what every scene uses.</summary>
    public sealed class App : MonoBehaviour
    {
        public static App It { get; private set; }
        public static bool Auto => Autopilot.On;
        public static int AutoIsland => Autopilot.Island;
        public static void Snap(string name) => Autopilot.Snap(name);

        public CameraRig Rig { get; private set; }
        public Light Sun { get; private set; }
        public Player Player { get; set; }
        public Stage Stage { get; private set; }
        public Story Story { get; private set; }

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        static void Begin()
        {
            if (!Environment.GetCommandLineArgs().Contains("-no-game")) new GameObject("App").AddComponent<App>();
        }

        void Awake()
        {
            It = this;
            DontDestroyOnLoad(gameObject);
            Application.targetFrameRate = -1;
            QualitySettings.skinWeights = SkinWeights.FourBones;
            Loc.Start();
            Sound.Start(gameObject);
            Sun = new GameObject("Sun").AddComponent<Light>();
            DontDestroyOnLoad(Sun.gameObject);
            Mood.Day(Sun);
            Rig = CameraRig.Make();
            Ui.Make();
            Autopilot.Start(gameObject);
            Story = gameObject.AddComponent<Story>();
        }

        void Update()
        {
            Controls.Watch();
            Sound.Tick(Time.unscaledDeltaTime);
            Stage?.tick?.Invoke(Time.deltaTime);
        }

        /// <summary>Takes away the place that is there and shows another.</summary>
        public void Enter(Stage stage)
        {
            outside?.Clear();
            outside = null;
            Stage?.Clear();
            Stage = stage;
        }

        Stage outside;

        /// <summary>Goes into something that stands in the place that is there, which waits until <see cref="Back"/>.</summary>
        public void Inside(Stage room)
        {
            outside = Stage;
            outside.root.gameObject.SetActive(false);
            Stage = room;
        }

        public Stage Back()
        {
            Stage.Clear();
            Stage = outside;
            outside = null;
            Stage.root.gameObject.SetActive(true);
            return Stage;
        }

        void OnApplicationQuit() => Story.Keep();
    }
}
