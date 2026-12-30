using System;
using System.IO;
using System.Linq;
using Heirloom.Art;
using UnityEditor;
using UnityEditor.Build;
using UnityEditor.Build.Reporting;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.UIElements;

namespace Heirloom.EditorTools
{
    /// <summary>Bakes every model and texture into the project and builds the game. ./unity.sh Heirloom.EditorTools.Build.Windows</summary>
    public static class Build
    {
        const string Generated = "Assets/Resources/Generated";
        const string Scene = "Assets/Main.unity";

        /// <summary>A mark of everything the models and textures are made from, so they are only baked again after a change.</summary>
        static string Mark()
        {
            using var sha = System.Security.Cryptography.SHA256.Create();
            var all = string.Concat(Directory.GetFiles("Assets/Scripts/Art", "*.cs").OrderBy(f => f, StringComparer.Ordinal).Select(File.ReadAllText));
            using var models = new MemoryStream();
            foreach (var n in Glb.Names)
            {
                var b = File.ReadAllBytes(Path.Combine(Glb.Folder, n + ".glb"));
                models.Write(b, 0, b.Length);
            }
            all += BitConverter.ToString(sha.ComputeHash(models.ToArray()));
            return BitConverter.ToString(sha.ComputeHash(System.Text.Encoding.UTF8.GetBytes(all))).Replace("-", "");
        }

        public static void Bake()
        {
            var note = Generated + "/mark.txt";
            var mark = Mark();
            if (File.Exists(note) && File.ReadAllText(note) == mark && File.Exists(Generated + "/Catalogue.asset")) return;
            AssetDatabase.DeleteAsset(Generated);
            Directory.CreateDirectory(Generated);
            AssetDatabase.Refresh();
            Library.Forget();
            var watch = System.Diagnostics.Stopwatch.StartNew();
            var catalogue = ScriptableObject.CreateInstance<Catalogue>();
            AssetDatabase.CreateAsset(catalogue, Generated + "/Catalogue.asset");
            AssetDatabase.StartAssetEditing();
            try
            {
                foreach (var name in Textures.All.Keys)
                {
                    var t = Library.Texture(name);
                    EditorUtility.CompressTexture(t, TextureFormat.BC7, TextureCompressionQuality.Normal);
                    t.Apply(false, true);
                    AssetDatabase.CreateAsset(t, $"{Generated}/tex_{name}.asset");
                    catalogue.textures.Add(t);
                }
                var triangles = 0L;
                foreach (var name in Glb.Names)
                {
                    var item = Library.Model(name);
                    triangles += item.mesh.triangles.Length / 3;
                    MeshUtility.Optimize(item.mesh);
                    MeshUtility.SetMeshCompression(item.mesh, ModelImporterMeshCompression.Low);
                    item.mesh.UploadMeshData(false);
                    AssetDatabase.CreateAsset(item.mesh, $"{Generated}/{name}.asset");
                    catalogue.models.Add(item);
                }
                Debug.Log($"BAKE {catalogue.models.Count} models, {triangles} triangles, {catalogue.textures.Count} textures in {watch.ElapsedMilliseconds} ms");
            }
            finally { AssetDatabase.StopAssetEditing(); }
            EditorUtility.SetDirty(catalogue);
            AssetDatabase.SaveAssets();
            File.WriteAllText(note, mark);
        }

        static void Interface()
        {
            const string path = "Assets/Resources/UI/Panel.asset";
            var panel = AssetDatabase.LoadAssetAtPath<PanelSettings>(path);
            if (!panel)
            {
                panel = ScriptableObject.CreateInstance<PanelSettings>();
                AssetDatabase.CreateAsset(panel, path);
            }
            panel.themeStyleSheet = AssetDatabase.LoadAssetAtPath<ThemeStyleSheet>("Assets/Resources/UI/Theme.tss");
            panel.scaleMode = PanelScaleMode.ScaleWithScreenSize;
            panel.referenceResolution = new Vector2Int(1600, 900);
            panel.screenMatchMode = PanelScreenMatchMode.MatchWidthOrHeight;
            panel.match = .5f;
            EditorUtility.SetDirty(panel);
        }

        public static void Windows()
        {
            Setup.Ensure();
            Interface();
            Bake();
            if (!File.Exists(Scene))
            {
                var scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene);
                EditorSceneManager.SaveScene(scene, Scene);
            }
            EditorBuildSettings.scenes = new[] { new EditorBuildSettingsScene(Scene, true) };
            PlayerSettings.bundleVersion = Sheet.Argument("-game-version", "1.0.0");
            PlayerSettings.SetScriptingBackend(NamedBuildTarget.Standalone, ScriptingImplementation.Mono2x);
            PlayerSettings.SetManagedStrippingLevel(NamedBuildTarget.Standalone, ManagedStrippingLevel.Low);
            AssetDatabase.SaveAssets();
            var report = BuildPipeline.BuildPlayer(new BuildPlayerOptions
            {
                scenes = new[] { Scene },
                locationPathName = (System.Environment.GetEnvironmentVariable("HEIRLOOM_BUILD") ?? "Build/HeirloomIsland") + "/HeirloomIsland.exe",
                target = BuildTarget.StandaloneWindows64,
                options = BuildOptions.CompressWithLz4HC,
            });
            Debug.Log($"BUILD {report.summary.result}, {report.summary.totalSize / 1048576} MB, {report.summary.totalErrors} errors, {report.summary.totalTime.TotalSeconds:0} s");
            if (report.summary.result != BuildResult.Succeeded) EditorApplication.Exit(1);
        }
    }
}
