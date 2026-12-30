using System;
using System.Collections.Generic;
using System.Globalization;
using UnityEngine;

namespace Heirloom.Core
{
    /// <summary>
    /// The game's text in luma's five languages, from Resources/strings.txt. luma passes its own language along
    /// with -lang; without it the computer's language is used.
    /// </summary>
    public static class Loc
    {
        public static readonly string[] Languages = { "en", "nl", "fr", "es", "zh" };
        static Dictionary<string, string[]> texts;
        static int language;

        public static string Language
        {
            get => Languages[language];
            set => language = Mathf.Max(0, Array.IndexOf(Languages, value));
        }

        public static void Start()
        {
            var args = Environment.GetCommandLineArgs();
            var i = Array.IndexOf(args, "-lang");
            Language = i >= 0 && i + 1 < args.Length ? args[i + 1] : CultureInfo.CurrentUICulture.TwoLetterISOLanguageName;
            texts ??= Parse(Resources.Load<TextAsset>("strings").text);
        }

        public static Dictionary<string, string[]> Parse(string source)
        {
            var made = new Dictionary<string, string[]>();
            string[] current = null;
            foreach (var raw in source.Split('\n'))
            {
                var line = raw.TrimEnd('\r');
                if (line.StartsWith("# ")) made[line[2..].Trim()] = current = new string[Languages.Length];
                else if (line.Length > 3 && line[2] == ':' && current != null)
                {
                    var l = Array.IndexOf(Languages, line[..2]);
                    if (l >= 0) current[l] = line[3..].Trim().Replace("\\n", "\n");
                }
            }
            return made;
        }

        public static string T(string key)
        {
            if (texts == null) Start();
            if (!texts.TryGetValue(key, out var all))
            {
                Debug.LogError("No text for " + key);
                return key;
            }
            return (all[language] ?? all[0]).Replace("{name}", Save.Data.name).Replace("{island}", Save.Data.islandName);
        }

        public static string T(string key, string what, object value) => T(key).Replace("{" + what + "}", value.ToString());
    }
}
