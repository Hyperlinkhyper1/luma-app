/// Entries made on arena.ai before the dashboard's arena screen existed, as the
/// operator named them on 2026-12-19: scene id to the day it was added, by
/// model. Scenes of these models that Codex, Claude Code or OpenCode built on
/// the operator's PC are left out, as AI Usage already has those runs.
const kArenaOlderEntries = <String, Map<String, String>>{
  'anthropic/claude-fable-5': {
    'pc_fable5_low': '2026-09-12T15:52Z',
    'pc_fable5_medium': '2026-09-13T23:14Z',
    'cruise_port_fable_5': '2026-10-14T22:19Z',
  },
  'anthropic/claude-fable-5.1': {
    'pagoda_fable51_high': '2026-09-10T22:09Z',
    'pagoda_fable51_max': '2026-09-10T22:09Z',
    'pagoda_fable51_low': '2026-09-11T22:53Z',
    'engine_fable51_high': '2026-09-11T22:53Z',
    'pc_fable51_low': '2026-09-13T23:14Z',
    'engine_fable51_low': '2026-09-30T16:48Z',
    'server_rack_fable_51_medium': '2026-10-03T21:55Z',
    'server_rack_fable_51_high': '2026-10-27T08:27Z',
  },
  'anthropic/claude-fable-5.2': {
    'pagoda_fable52_max': '2026-11-18T16:02Z',
  },
  'bytedance-seed/seed-2.1-pro': {
    'pagoda_seed21_pro': '2026-09-10T22:09Z',
    'server_rack_seed_21_pro': '2026-10-03T22:24Z',
  },
  'bytedance-seed/seed-2.1-pro-preview': {
    'cathedral_seed21_pro_preview': '2026-12-04T16:56Z',
  },
  'mistralai/mistral-medium-3-5': {
    'pagoda_mistralmedium35': '2026-09-08T21:00Z',
    'pc_mistralmedium35': '2026-09-15T19:07Z',
    'keyboard_mistral_35_medium': '2026-10-01T06:35Z',
    'sports_car_mistral_35_medium': '2026-10-14T17:06Z',
  },
  'moonshotai/kimi-k2.6': {
    'pagoda_kimi_k26': '2026-10-07T10:36Z',
  },
  'moonshotai/kimi-k2.7-code': {
    'pagoda_kimi_k27': '2026-09-10T22:09Z',
  },
  'moonshotai/kimi-k3': {
    'server_rack_kimi_k3': '2026-10-04T10:57Z',
    'website_landing_page_kimi_k3_low': '2026-12-05T16:02Z',
  },
  'moonshotai/kimi-k3.1-pro': {
    'website_landing_page_kimi_k31_pro_max': '2026-12-05T12:30Z',
  },
  'openai/gpt-6-astra': {
    'pagoda_gpt6_astra_max': '2026-09-10T22:09Z',
    'engine_gpt6_astra_max': '2026-09-10T22:45Z',
    'pagoda_gpt6_astra_high': '2026-09-11T23:19Z',
    'keyboard_astra_6_max': '2026-09-30T22:30Z',
    'server_rack_gpt_6_astra_max': '2026-10-03T20:23Z',
    'cathedral_gpt6_astra_max': '2026-12-04T16:56Z',
    'website_landing_page_gpt_6_astra_max': '2026-12-05T16:02Z',
    'website_landing_page_gpt_6_astra_xhigh': '2026-12-05T16:02Z',
    'butterfly_knife_gpt_astra_6_xhigh': '2026-12-06T11:54Z',
  },
  'openai/gpt-6.2-astra': {
    'cathedral_gpt_62_astra_xhigh': '2026-12-04T16:56Z',
    'cathedral_gpt_62_astra_ultra_2': '2026-12-04T16:56Z',
  },
  'qwen/qwen3.7-max': {
    'engine_qwen37_max': '2026-09-11T22:53Z',
    'pc_qwen37_max': '2026-09-13T23:14Z',
    'keyboard_qwen_37_max': '2026-09-30T18:23Z',
    'server_rack_qwen_37_max': '2026-10-04T00:01Z',
    'cruise_port_37_max': '2026-10-15T10:24Z',
  },
  'qwen/qwen3.8-27b': {
    'pagoda_qwen_3_8_27b': '2026-09-10T22:09Z',
    'pc_qwen_3_8_27b': '2026-09-13T23:14Z',
    'keyboard_qwen_3_8_27b': '2026-09-30T16:48Z',
    'server_rack_qwen_38': '2026-10-03T18:42Z',
  },
  'qwen/qwen3.8-flash': {
    'keyboard_qwen_38_flash_high': '2026-09-30T18:22Z',
  },
  'qwen/qwen3.8-flash-next': {
    'server_rack_qwen_38_flash_next': '2026-10-04T10:30Z',
  },
  'qwen/qwen3.8-max-0902': {
    'pc_qwen38_0902_max': '2026-09-13T23:14Z',
    'cruise_port_38_max_0902_max': '2026-10-15T10:24Z',
  },
  'x-ai/grok-4.5': {
    'pagoda_grok45': '2026-09-08T21:00Z',
    'pc_grok45_medium': '2026-09-17T23:32Z',
  },
  'x-ai/grok-4.6': {
    'pagoda_grok46_medium': '2026-09-08T21:00Z',
    'engine_grok46_xhigh': '2026-09-11T22:53Z',
    'pc_grok46_xhigh': '2026-09-13T23:14Z',
    'pagoda_grok46_xhigh': '2026-09-24T22:55Z',
    'server_rack_grok_46_high': '2026-10-03T22:23Z',
    'server_rack_grok_46_xhigh': '2026-10-04T09:51Z',
  },
  'x-ai/grok-4.7': {
    'pagoda_grok47_xhigh': '2026-09-24T22:55Z',
    'cathedral_grok47_xhigh': '2026-09-24T22:55Z',
    'keyboard_grok_47_xhigh': '2026-09-30T21:52Z',
    'server_rack_grok_47_xhigh': '2026-10-04T11:26Z',
    'cruise_port_grok_47_xhigh': '2026-10-15T10:25Z',
  },
  'xiaomi/mimo-v2.5-pro': {
    'pc_mimo_v25_pro': '2026-09-13T23:14Z',
    'cathedral_mimo_v25_pro': '2026-09-24T22:55Z',
  },
  'xiaomi/mimo-v2.6-flash': {
    'keyboard_mimo_26_flash': '2026-10-01T09:35Z',
  },
  'xiaomi/mimo-v2.6-pro': {
    'train_world_mimo_v26_pro': '2026-10-15T18:57Z',
    'website_landing_page_mimo_v26_pro_high': '2026-12-05T16:02Z',
  },
  'xiaomi/mimo-v6-pro': {
    'server_rack_mimo_v6_pro': '2026-10-03T18:41Z',
  },
};
