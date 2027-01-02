using System.IO;
using UnityEditor;
using UnityEngine;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

namespace Heirloom.EditorTools
{
    /// <summary>Project settings and the render pipeline, made by code so nothing has to be clicked together.</summary>
    public static class Setup
    {
        const string Folder = "Assets/Settings";

        public static void Ensure()
        {
            Directory.CreateDirectory(Folder);
            var pipeline = AssetDatabase.LoadAssetAtPath<UniversalRenderPipelineAsset>(Folder + "/Pipeline.asset");
            if (!pipeline)
            {
                var renderer = ScriptableObject.CreateInstance<UniversalRendererData>();
                renderer.postProcessData = AssetDatabase.LoadAssetAtPath<PostProcessData>(UniversalRenderPipelineAsset.packagePath + "/Runtime/Data/PostProcessData.asset");
                renderer.renderingMode = RenderingMode.Forward;
                AssetDatabase.CreateAsset(renderer, Folder + "/Renderer.asset");
                ResourceReloader.ReloadAllNullIn(renderer, UniversalRenderPipelineAsset.packagePath);
                pipeline = UniversalRenderPipelineAsset.Create(renderer);
                AssetDatabase.CreateAsset(pipeline, Folder + "/Pipeline.asset");
            }
            var made = AssetDatabase.LoadAssetAtPath<UniversalRendererData>(Folder + "/Renderer.asset");
            made.copyDepthMode = CopyDepthMode.ForcePrepass;
            if (!made.rendererFeatures.Exists(f => f is ScreenSpaceAmbientOcclusion))
            {
                var corners = ScriptableObject.CreateInstance<ScreenSpaceAmbientOcclusion>();
                corners.name = "Corners";
                AssetDatabase.AddObjectToAsset(corners, made);
                made.rendererFeatures.Add(corners);
            }
            var feature = made.rendererFeatures.Find(f => f is ScreenSpaceAmbientOcclusion);
            var soft = new SerializedObject(feature);
            soft.FindProperty("m_Settings.Source").intValue = 0;
            soft.FindProperty("m_Settings.NormalSamples").intValue = 1;
            soft.FindProperty("m_Settings.Downsample").boolValue = false;
            soft.FindProperty("m_Settings.AfterOpaque").boolValue = false;
            soft.FindProperty("m_Settings.Intensity").floatValue = 1.9f;
            soft.FindProperty("m_Settings.Radius").floatValue = .42f;
            soft.FindProperty("m_Settings.DirectLightingStrength").floatValue = .58f;
            soft.FindProperty("m_Settings.Falloff").floatValue = 100;
            soft.ApplyModifiedPropertiesWithoutUndo();
            made.SetDirty();
            EditorUtility.SetDirty(made);
            pipeline.supportsCameraDepthTexture = true;
            pipeline.supportsCameraOpaqueTexture = false;
            pipeline.supportsHDR = true;
            pipeline.msaaSampleCount = 4;
            pipeline.shadowDistance = 36;
            pipeline.shadowCascadeCount = 2;
            pipeline.cascade2Split = .45f;
            pipeline.shadowDepthBias = .75f;
            pipeline.shadowNormalBias = .38f;
            pipeline.maxAdditionalLightsCount = 6;
            var so = new SerializedObject(pipeline);
            so.FindProperty("m_MainLightShadowmapResolution").intValue = 4096;
            so.FindProperty("m_SoftShadowsSupported").boolValue = true;
            so.FindProperty("m_SoftShadowQuality").intValue = (int)SoftShadowQuality.High;
            so.FindProperty("m_AdditionalLightsRenderingMode").intValue = (int)LightRenderingMode.PerPixel;
            so.ApplyModifiedPropertiesWithoutUndo();
            EditorUtility.SetDirty(pipeline);
            GraphicsSettings.defaultRenderPipeline = pipeline;
            for (var i = 0; i < QualitySettings.names.Length; i++)
            {
                QualitySettings.SetQualityLevel(i, false);
                QualitySettings.renderPipeline = pipeline;
                QualitySettings.vSyncCount = 1;
            }

            PlayerSettings.companyName = "luma";
            PlayerSettings.productName = "Heirloom Island";
            PlayerSettings.colorSpace = ColorSpace.Linear;
            PlayerSettings.defaultScreenWidth = 1600;
            PlayerSettings.defaultScreenHeight = 900;
            PlayerSettings.fullScreenMode = FullScreenMode.Windowed;
            PlayerSettings.resizableWindow = true;
            PlayerSettings.runInBackground = true;
            PlayerSettings.forceSingleInstance = false;
            PlayerSettings.SplashScreen.showUnityLogo = true;
            PlayerSettings.SplashScreen.backgroundColor = new Color(.21f, .5f, .55f);
            PlayerSettings.stripEngineCode = true;
            PlayerSettings.SetStackTraceLogType(LogType.Log, StackTraceLogType.None);
            var settings = new SerializedObject(AssetDatabase.LoadAllAssetsAtPath("ProjectSettings/ProjectSettings.asset")[0]);
            settings.FindProperty("activeInputHandler").intValue = 1;
            settings.ApplyModifiedPropertiesWithoutUndo();
            AssetDatabase.SaveAssets();
        }
    }
}
