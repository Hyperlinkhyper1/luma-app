using System;
using System.Collections.Generic;
using System.IO;
using Heirloom.Game;
using UnityEngine;

namespace Heirloom.Core
{
    [Serializable]
    public sealed class Stack
    {
        public string item;
        public int count;
    }

    [Serializable]
    public sealed class Gone
    {
        public int id;
        public long until;
    }

    /// <summary>Something the player can put down: furniture, or a sapling that grows.</summary>
    [Serializable]
    public sealed class Placed
    {
        public string item;
        public float x, z, turn;
        /// <summary>In the tent, or else on the island.</summary>
        public bool inside;
        public long since;

        public Vector2 At => new(x, z);
    }

    [Serializable]
    public sealed class SaveData
    {
        public int version = 1;
        public string name = "";
        public string islandName = "";
        public string shape = "";
        /// <summary>The last part of the story that was reached.</summary>
        public string chapter = "creator";
        public Look look = new();
        public int coins = 12;
        public int task;
        public int trees, stones, finds;
        public bool chestOpen, hat;
        public float x, z;
        public List<Stack> bag = new();
        public List<Gone> gone = new();
        /// <summary>What stands in the tent and around it. Before anything was moved it is still empty and unfurnished.</summary>
        public List<Placed> placed = new();
        public bool furnished;
        /// <summary>What is on the hotbar, with an empty text for a free place, and which of them is in hand or -1.</summary>
        public List<string> bar = new();
        public int hand = -1;

        public const int BarSize = 8;
        static readonly string[] Heirlooms = { "axe", "pickaxe", "hat", "journal", "photo" };

        /// <summary>Everything the player has, in the order of the bag.</summary>
        public List<Stack> Everything()
        {
            var all = new List<Stack>();
            if (chestOpen) foreach (var h in Heirlooms) all.Add(new Stack { item = h, count = 1 });
            foreach (var s in bag) if (s.count > 0) all.Add(s);
            return all;
        }

        public bool Has(string item) => chestOpen && Array.IndexOf(Heirlooms, item) >= 0 || Count(item) > 0;

        /// <summary>Makes the hotbar fit what the player has, also in a game that was saved before there was one.</summary>
        public void Tidy()
        {
            var first = bar.Count == 0;
            while (bar.Count < BarSize) bar.Add("");
            for (var i = 0; i < bar.Count; i++) if (bar[i] != "" && !Has(bar[i])) bar[i] = "";
            if (first && chestOpen)
            {
                bar[0] = "axe";
                bar[1] = "pickaxe";
            }
            else if (first) bar.Clear();
            if (hand >= bar.Count) hand = -1;
        }

        public string InHand => hand >= 0 && hand < bar.Count && bar[hand] != "" ? bar[hand] : null;

        /// <summary>Puts something in the first free place of the hotbar, or in the last one when there is none.</summary>
        public int ToBar(string item, bool force)
        {
            Tidy();
            if (bar.Count == 0) return -1;
            var i = bar.IndexOf(item);
            if (i >= 0) return i;
            i = bar.IndexOf("");
            if (i < 0) { if (!force) return -1; i = hand >= 0 ? hand : BarSize - 1; }
            bar[i] = item;
            return i;
        }

        public int Count(string item)
        {
            foreach (var s in bag) if (s.item == item) return s.count;
            return 0;
        }

        public void Give(string item, int count)
        {
            foreach (var s in bag)
                if (s.item == item) { s.count += count; return; }
            bag.Add(new Stack { item = item, count = count });
        }

        public void Lose(string item)
        {
            foreach (var s in bag) if (s.item == item) s.count--;
            bag.RemoveAll(s => s.count <= 0);
            Tidy();
        }
    }

    /// <summary>
    /// The saved game: one JSON file. It is written next to the old one and then takes its place, so a power cut
    /// never leaves half a file, and the one before stays as a spare.
    /// </summary>
    public static class Save
    {
        public static SaveData Data { get; private set; } = new();
        static string folder;

        public static string Folder
        {
            get
            {
                if (folder != null) return folder;
                var args = Environment.GetCommandLineArgs();
                var i = Array.IndexOf(args, "-saves");
                return folder = i >= 0 && i + 1 < args.Length ? args[i + 1] : Application.persistentDataPath;
            }
        }

        static string Main => Path.Combine(Folder, "island.json");
        static string Spare => Path.Combine(Folder, "island.old.json");

        public static bool Exists => Read(Main) != null || Read(Spare) != null;

        static SaveData Read(string path)
        {
            try
            {
                if (!File.Exists(path)) return null;
                var data = JsonUtility.FromJson<SaveData>(File.ReadAllText(path));
                return data != null && data.version >= 1 && !string.IsNullOrEmpty(data.name) ? data : null;
            }
            catch (Exception e)
            {
                Debug.LogWarning("Could not read " + path + ": " + e.Message);
                return null;
            }
        }

        public static void Load() => Data = Read(Main) ?? Read(Spare) ?? new SaveData();

        public static void Fresh() => Data = new SaveData();

        public static bool Write()
        {
            try
            {
                Directory.CreateDirectory(Folder);
                var part = Main + ".part";
                using (var stream = new FileStream(part, FileMode.Create, FileAccess.Write))
                using (var writer = new StreamWriter(stream))
                {
                    writer.Write(JsonUtility.ToJson(Data));
                    writer.Flush();
                    stream.Flush(true);
                }
                if (Read(Main) != null) File.Replace(part, Main, Spare);
                else
                {
                    if (File.Exists(Main)) File.Delete(Main);
                    File.Move(part, Main);
                }
                return true;
            }
            catch (Exception e)
            {
                Debug.LogError("Could not save: " + e.Message);
                return false;
            }
        }
    }
}
