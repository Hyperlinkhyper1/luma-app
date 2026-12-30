using UnityEditor;
using UnityEngine;

namespace Heirloom.EditorTools
{
    /// <summary>Keeps the music small on disk and out of memory: it is read while it plays.</summary>
    public sealed class MusicImport : AssetPostprocessor
    {
        void OnPreprocessAudio()
        {
            if (!assetPath.Contains("Resources/Music")) return;
            var importer = (AudioImporter)assetImporter;
            var s = importer.defaultSampleSettings;
            s.loadType = AudioClipLoadType.Streaming;
            s.compressionFormat = AudioCompressionFormat.Vorbis;
            s.quality = .6f;
            importer.defaultSampleSettings = s;
        }
    }
}
