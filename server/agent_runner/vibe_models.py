"""Saves the signed-in Mistral account's model catalog where Vibe keeps it.

Vibe has no command that lists models: it fetches this file when a session
starts. This does only that fetch, with Vibe's own code and sign-in, so the
models can be picked before the first run and no allowance is spent. Run it as
the harness's user with the Python Vibe is installed in; it uses Vibe's
internals, so check it when the pinned version in the Dockerfile changes.
"""

import asyncio
import sys

from vibe.app_server._model_catalog_service import ModelCatalogKey
from vibe.core.config.default_orchestrator import build_default_orchestrator
from vibe.core.config.harness_files import init_harness_files_manager
from vibe.core.model_catalog.cache import store_cached_model_catalog
from vibe.core.model_catalog.client import fetch_model_catalog


async def main() -> str | None:
    init_harness_files_manager("user")
    orchestrator = await build_default_orchestrator()
    key = await ModelCatalogKey.of(orchestrator.config, None)
    if key is None:
        return "no usable Mistral sign-in"
    catalog = await fetch_model_catalog(key.api_base, key.credentials)
    if catalog is None:
        return "Mistral did not return a model catalog"
    store_cached_model_catalog(key.disk_key, catalog)
    return None


if __name__ == "__main__":
    sys.exit(asyncio.run(main()))
