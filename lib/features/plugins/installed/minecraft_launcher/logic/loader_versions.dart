import 'fabric_installer.dart';
import 'forge_installer.dart';
import 'neoforge_installer.dart';
import 'quilt_installer.dart';

const modLoaders = ['fabric', 'forge', 'neoforge', 'quilt'];

/// The builds of [loader] that exist for [mcVersion], best pick first. Empty
/// for vanilla and for versions the loader does not support.
Future<List<String>> fetchLoaderVersions(
  String loader,
  String mcVersion,
) async {
  switch (loader) {
    case 'fabric':
      return [
        for (final v in await FabricInstaller.fetchLoaderVersions(mcVersion))
          v.version,
      ];
    case 'quilt':
      return [
        for (final v in await QuiltInstaller.fetchLoaderVersions(mcVersion))
          v.version,
      ];
    case 'forge':
      final promos = await ForgeInstaller.fetchPromotions();
      return {
        ?promos['$mcVersion-recommended'],
        ?promos['$mcVersion-latest'],
      }.toList();
    case 'neoforge':
      return NeoForgeInstaller.fetchVersions(mcVersion);
    default:
      return const [];
  }
}
