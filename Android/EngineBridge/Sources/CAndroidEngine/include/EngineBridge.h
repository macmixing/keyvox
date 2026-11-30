#pragma once
#include <stdbool.h>
#include <stdint.h>
void keyvox_engine_event(const char *json);
void keyvox_engine_log_info(const char *message);
void keyvox_engine_configure(const char *resources, const char *models, const char *dictionary,
    const char *promotions, const char *runtime, const char *soc, const char *app_version,
    bool auto_paragraphs_enabled, bool list_formatting_enabled);
void keyvox_engine_set_app_settings(bool auto_paragraphs_enabled, bool list_formatting_enabled);
void keyvox_engine_transcribe(const char *path, int64_t request);
void keyvox_engine_cancel(void);
void keyvox_engine_download(void);
void keyvox_promotions_configure(const char *app_version, bool uses_bundled_manifest, const char *preview_campaign_id,
    bool shows_used_campaigns, const char *reset_used_campaigns);
void keyvox_promotions_record_action(const char *campaign_id);
void keyvox_promotions_dismiss(const char *campaign_id);
void keyvox_promotions_set_language(const char *language_code);
void keyvox_promotions_refresh(void);
void keyvox_promotions_went_to_background(void);
uint8_t *keyvox_engine_compose(const uint8_t *transcript, int32_t transcript_length,
    const uint8_t *preceding, int32_t preceding_length, bool preceding_truncated,
    const uint8_t *following, int32_t following_length, bool following_truncated,
    int32_t *output_length);
void keyvox_engine_free_bytes(uint8_t *bytes);
void keyvox_dictionary_event(const uint8_t *json, int32_t length);
void keyvox_dictionary_list(int64_t request);
void keyvox_dictionary_add(int64_t request, const uint8_t *phrase, int32_t phrase_length);
void keyvox_dictionary_update(int64_t request, const char *identifier,
    const uint8_t *phrase, int32_t phrase_length);
void keyvox_dictionary_delete(int64_t request, const char *identifier);
void keyvox_dictionary_clear_warnings(int64_t request);
int keyvox_extract_model_member(const char *archive, const char *member, const char *destination, int64_t size);
