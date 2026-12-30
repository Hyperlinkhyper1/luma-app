using System.Collections.Generic;
using UnityEngine;

namespace Heirloom.Audio
{
    /// <summary>
    /// Plays the sound effects and the music. All of it is files out of Unity Asset Store packs, which sounds.mjs puts
    /// in Resources/Sounds and Resources/Music. Without a music pack there is no music, only the sounds of the place.
    /// </summary>
    public static class Sound
    {
        static readonly Dictionary<string, AudioClip> clips = new();
        static readonly HashSet<string> played = new(), missing = new();
        static AudioSource effects, voice, songA, loop;
        static string wantedSong, wantedLoop;
        static float loopVolume, music, effect;

        public static float MusicVolume
        {
            get => music;
            set => music = value;
        }

        public static float EffectVolume
        {
            get => effect;
            set => effect = value;
        }

        public static void Start(GameObject on)
        {
            music = PlayerPrefs.GetFloat("music", .6f);
            effect = PlayerPrefs.GetFloat("sound", .8f);
            AudioSource Source(bool repeat)
            {
                var s = on.AddComponent<AudioSource>();
                s.playOnAwake = false;
                s.spatialBlend = 0;
                s.loop = repeat;
                return s;
            }
            effects = Source(false);
            voice = Source(false);
            songA = Source(true);
            loop = Source(true);
            foreach (var clip in Resources.LoadAll<AudioClip>("Sounds")) clips[clip.name] = clip;
            foreach (var clip in Resources.LoadAll<AudioClip>("Music")) clips[clip.name] = clip;
        }

        public static void Keep()
        {
            PlayerPrefs.SetFloat("music", music);
            PlayerPrefs.SetFloat("sound", effect);
            PlayerPrefs.Save();
        }

        public static void Tick(float dt)
        {
            Fade(songA, wantedSong, music * .55f, dt * .8f);
            Fade(loop, wantedLoop, effect * loopVolume, dt * 1.6f);
        }

        static void Fade(AudioSource s, string wanted, float volume, float step)
        {
            if (!s) return;
            var playing = s.clip ? s.clip.name : null;
            if (playing != wanted)
            {
                s.volume = Mathf.MoveTowards(s.volume, 0, step);
                if (s.volume > 0 && s.isPlaying) return;
                s.Stop();
                s.clip = null;
                if (wanted == null || !clips.TryGetValue(wanted, out var next)) return;
                s.clip = next;
                s.Play();
                return;
            }
            if (playing != null) s.volume = Mathf.MoveTowards(s.volume, volume, step);
        }

        /// <summary>For the self-playing test: which effects were heard, and which had no file.</summary>
        public static string Report => $"sounds played: {string.Join(" ", played)}\nsounds missing: {string.Join(" ", missing)}";

        public static void Song(string name)
        {
            wantedSong = "song_" + name;
            (clips.ContainsKey(wantedSong) ? played : missing).Add(wantedSong);
        }

        public static void Around(string name, float volume = .5f)
        {
            wantedLoop = name;
            if (name != null) (clips.ContainsKey(name) ? played : missing).Add(name);
            loopVolume = volume;
        }

        public static void Play(string name, float volume = 1, float pitch = 1)
        {
            var there = clips.TryGetValue(name, out var clip);
            (there ? played : missing).Add(name);
            if (!effects || !there) return;
            effects.pitch = pitch;
            effects.PlayOneShot(clip, volume * effect);
        }

        /// <summary>One syllable of the made-up language everybody speaks.</summary>
        public static void Speak(char letter, float pitch)
        {
            if (!voice || !clips.TryGetValue("voice", out var clip)) return;
            voice.pitch = pitch * (1 + (char.ToLowerInvariant(letter) * 7 % 11 - 5) * .045f);
            voice.PlayOneShot(clip, .42f * effect);
        }
    }
}
