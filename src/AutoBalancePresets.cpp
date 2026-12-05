/*
 * Copyright (C) 2018 AzerothCore <http://www.azerothcore.org>
 * Copyright (C) 2012 CVMagic <http://www.trinitycore.org/f/topic/6551-vas-autobalance/>
 * Adapted for TortoiseWoW / Turtle WoW (Vanilla 1.12.1 / client 1.18.1.7272)
 */

#include "AutoBalancePresets.h"
#include "Config/Config.h"
#include "Log.h"
#include "StringFormat.h"
#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdlib>

namespace
{
std::string ToLowerAscii(std::string value)
{
    std::transform(value.begin(), value.end(), value.begin(), [](unsigned char c)
    {
        return static_cast<char>(std::tolower(c));
    });
    return value;
}

std::string NormalizeKey(std::string const& name, std::string const& fallback)
{
    std::string key;
    for (unsigned char c : name)
    {
        if (std::isalnum(c))
            key.push_back(static_cast<char>(std::tolower(c)));
        else if (c == '_' || c == '-')
            key.push_back(static_cast<char>(c));
    }
    return key.empty() ? fallback : key;
}

std::string SanitizeHexColor(std::string raw, std::string const& fallback)
{
    std::string out;
    for (unsigned char c : raw)
    {
        if (std::isxdigit(c))
            out.push_back(static_cast<char>(std::tolower(c)));
    }
    if (out.size() == 6)
        return out;
    return fallback;
}

uint8 ParseConfigLevelMode(std::string const& key, uint8 defaultMode)
{
    std::string const raw = sConfig.GetStringDefault(key.c_str(), "");
    if (raw.empty())
        return defaultMode;

    int8 parsed = static_cast<int8>(defaultMode);
    if (AutoBalancePresetRegistry::ParseLevelMode(raw, parsed, false) && parsed >= 0)
        return static_cast<uint8>(parsed);

    return defaultMode;
}
} // namespace

AutoBalancePresetRegistry& AutoBalancePresetRegistry::Instance()
{
    static AutoBalancePresetRegistry instance;
    return instance;
}

AutoBalancePresetDefinition AutoBalancePresetRegistry::MakeDefaultPreset(uint8 id)
{
    AutoBalancePresetDefinition p;
    p.id = id;
    switch (id)
    {
        case 0:
            p.key = "traveler";
            p.name = "Traveler";
            p.colorHex = "66ccff";
            p.mobHealth = 0.70f;
            p.mobDamage = 0.70f;
            p.mobMana = 0.85f;
            p.mobArmor = 0.85f;
            p.mobCCDuration = 0.75f;
            p.mobAttackSpeed = 1.10f;
            p.mobScale = 1.00f;
            p.mobLevelMode = AB_LEVEL_MODE_OFFSET;
            p.mobLevelValue = -2;
            p.bossHealth = 0.75f;
            p.bossDamage = 0.75f;
            p.bossMana = 0.90f;
            p.bossArmor = 0.85f;
            p.bossCCDuration = 0.75f;
            p.bossAttackSpeed = 1.05f;
            p.bossScale = 1.00f;
            p.bossLevelMode = AB_LEVEL_MODE_OFFSET;
            p.bossLevelValue = -1;
            p.xpMultiplier = 1.00f;
            p.goldMultiplier = 1.00f;
            p.repMultiplier = 1.00f;
            p.dropRateMultiplier = 1.00f;
            p.extraBossRolls = 0;
            p.minBonusQuality = 2;
            p.bonusTokenId = 0;
            p.bonusTokenCount = 0;
            p.respawnMultiplier = 1.00f;
            break;

        case 1:
            p.key = "adventurer";
            p.name = "Adventurer";
            p.colorHex = "4cff00";
            p.xpMultiplier = 1.00f;
            p.goldMultiplier = 1.00f;
            p.repMultiplier = 1.00f;
            p.dropRateMultiplier = 1.00f;
            p.extraBossRolls = 0;
            p.minBonusQuality = 2;
            p.bonusTokenId = 0;
            p.bonusTokenCount = 0;
            p.respawnMultiplier = 1.00f;
            break;

        case 2:
            p.key = "veteran";
            p.name = "Veteran";
            p.colorHex = "3399ff";
            p.mobHealth = 1.35f;
            p.mobDamage = 1.20f;
            p.mobMana = 1.15f;
            p.mobArmor = 1.10f;
            p.mobCCDuration = 1.05f;
            p.mobAttackSpeed = 0.97f;
            p.mobScale = 1.03f;
            p.mobLevelMode = AB_LEVEL_MODE_OFFSET;
            p.mobLevelValue = 1;
            p.bossHealth = 1.50f;
            p.bossDamage = 1.30f;
            p.bossMana = 1.20f;
            p.bossArmor = 1.12f;
            p.bossCCDuration = 1.08f;
            p.bossAttackSpeed = 0.95f;
            p.bossScale = 1.05f;
            p.bossLevelMode = AB_LEVEL_MODE_OFFSET;
            p.bossLevelValue = 2;
            p.xpMultiplier = 1.20f;
            p.goldMultiplier = 1.20f;
            p.repMultiplier = 1.20f;
            p.dropRateMultiplier = 1.25f;
            p.extraBossRolls = 0;
            p.minBonusQuality = 2;
            p.bonusTokenId = 0;
            p.bonusTokenCount = 1;
            p.respawnMultiplier = 1.00f;
            break;

        case 3:
            p.key = "heroic";
            p.name = "Heroic";
            p.colorHex = "a335ee";
            p.mobHealth = 1.85f;
            p.mobDamage = 1.45f;
            p.mobMana = 1.30f;
            p.mobArmor = 1.18f;
            p.mobCCDuration = 1.10f;
            p.mobAttackSpeed = 0.94f;
            p.mobScale = 1.06f;
            p.mobLevelMode = AB_LEVEL_MODE_OFFSET;
            p.mobLevelValue = 2;
            p.bossHealth = 2.15f;
            p.bossDamage = 1.65f;
            p.bossMana = 1.40f;
            p.bossArmor = 1.22f;
            p.bossCCDuration = 1.12f;
            p.bossAttackSpeed = 0.91f;
            p.bossScale = 1.10f;
            p.bossLevelMode = AB_LEVEL_MODE_OFFSET;
            p.bossLevelValue = 3;
            p.xpMultiplier = 1.45f;
            p.goldMultiplier = 1.45f;
            p.repMultiplier = 1.45f;
            p.dropRateMultiplier = 1.55f;
            p.extraBossRolls = 1;
            p.minBonusQuality = 3;
            p.bonusTokenId = 0;
            p.bonusTokenCount = 2;
            p.respawnMultiplier = 1.00f;
            break;

        case 10:
            // Local Turtle WoW adaptation of Dragonflight S4 tiering (Heroic < Mythic < Mythic+).
            p.key = "mythic";
            p.name = "Mythic";
            p.colorHex = "ff8000";
            p.mobHealth = 2.50f;
            p.mobDamage = 1.75f;
            p.mobMana = 1.45f;
            p.mobArmor = 1.25f;
            p.mobCCDuration = 1.15f;
            p.mobAttackSpeed = 0.91f;
            p.mobScale = 1.09f;
            p.mobLevelMode = AB_LEVEL_MODE_OFFSET;
            p.mobLevelValue = 3;
            p.bossHealth = 3.00f;
            p.bossDamage = 2.00f;
            p.bossMana = 1.60f;
            p.bossArmor = 1.30f;
            p.bossCCDuration = 1.18f;
            p.bossAttackSpeed = 0.88f;
            p.bossScale = 1.15f;
            p.bossLevelMode = AB_LEVEL_MODE_OFFSET;
            p.bossLevelValue = 4;
            p.xpMultiplier = 1.75f;
            p.goldMultiplier = 1.85f;
            p.repMultiplier = 1.75f;
            p.dropRateMultiplier = 1.90f;
            p.extraBossRolls = 2;
            p.minBonusQuality = 3;
            p.bonusTokenId = 0;
            p.bonusTokenCount = 3;
            p.respawnMultiplier = 1.00f;
            break;

        case 11:
            // Local adaptation of TWW Season 2 (+7% health/damage per keystone level):
            // 5-keystone-equivalent step above Mythic (1.07^5 ~= 1.4026x) with conservative secondary scaling.
            p.key = "mythicplus";
            p.name = "Mythic+";
            p.colorHex = "e6cc80";
            p.mobHealth = 3.50f;
            p.mobDamage = 2.45f;
            p.mobMana = 1.60f;
            p.mobArmor = 1.32f;
            p.mobCCDuration = 1.20f;
            p.mobAttackSpeed = 0.88f;
            p.mobScale = 1.12f;
            p.mobLevelMode = AB_LEVEL_MODE_OFFSET;
            p.mobLevelValue = 4;
            p.bossHealth = 4.20f;
            p.bossDamage = 2.80f;
            p.bossMana = 1.75f;
            p.bossArmor = 1.38f;
            p.bossCCDuration = 1.22f;
            p.bossAttackSpeed = 0.85f;
            p.bossScale = 1.20f;
            p.bossLevelMode = AB_LEVEL_MODE_OFFSET;
            p.bossLevelValue = 5;
            p.xpMultiplier = 2.15f;
            p.goldMultiplier = 2.35f;
            p.repMultiplier = 2.10f;
            p.dropRateMultiplier = 2.25f;
            p.extraBossRolls = 3;
            p.minBonusQuality = 3;
            p.bonusTokenId = 0;
            p.bonusTokenCount = 4;
            p.respawnMultiplier = 1.00f;
            break;

        default:
            p.key = AutoBalanceFormatting::StringFormat("custom{}", static_cast<uint32>(id));
            p.name = AutoBalanceFormatting::StringFormat("Custom {}", static_cast<uint32>(id));
            p.colorHex = "ffffff";
            break;
    }
    return p;
}

AutoBalancePresetDefinition AutoBalancePresetRegistry::LoadPresetSlot(uint8 id, AutoBalancePresetDefinition const& defaults)
{
    std::string const prefix = AutoBalanceFormatting::StringFormat("AutoBalance.Preset.{}.", static_cast<uint32>(id));

    AutoBalancePresetDefinition p = defaults;
    p.id = id;
    p.name = SanitizeWireText(sConfig.GetStringDefault((prefix + "Name").c_str(), defaults.name.c_str()), 32);
    if (p.name.empty())
        p.name = defaults.name;

    std::string const defaultKey = (p.name == defaults.name && !defaults.key.empty())
        ? defaults.key
        : NormalizeKey(p.name, defaults.key);
    p.key = SanitizeWireText(ToLowerAscii(sConfig.GetStringDefault((prefix + "Key").c_str(), defaultKey.c_str())), 24);
    if (p.key.empty())
        p.key = defaultKey;

    p.colorHex = SanitizeHexColor(sConfig.GetStringDefault((prefix + "Color").c_str(), defaults.colorHex.c_str()), defaults.colorHex);

    p.mobHealth      = std::max(0.05f, sConfig.GetFloatDefault((prefix + "Mob.Health").c_str(), defaults.mobHealth));
    p.mobDamage      = std::max(0.05f, sConfig.GetFloatDefault((prefix + "Mob.Damage").c_str(), defaults.mobDamage));
    p.mobMana        = std::max(0.05f, sConfig.GetFloatDefault((prefix + "Mob.Mana").c_str(), defaults.mobMana));
    p.mobArmor       = std::max(0.05f, sConfig.GetFloatDefault((prefix + "Mob.Armor").c_str(), defaults.mobArmor));
    p.mobCCDuration  = std::max(0.10f, sConfig.GetFloatDefault((prefix + "Mob.CCDuration").c_str(), defaults.mobCCDuration));
    p.mobAttackSpeed = std::max(0.25f, std::min(3.0f, sConfig.GetFloatDefault((prefix + "Mob.AttackSpeed").c_str(), defaults.mobAttackSpeed)));
    p.mobScale       = std::max(0.25f, std::min(3.0f, sConfig.GetFloatDefault((prefix + "Mob.Scale").c_str(), defaults.mobScale)));
    p.mobLevelMode   = ParseConfigLevelMode(prefix + "Mob.LevelMode", defaults.mobLevelMode);
    p.mobLevelValue  = static_cast<int16>(std::max(-50, std::min(75, sConfig.GetIntDefault((prefix + "Mob.LevelValue").c_str(), defaults.mobLevelValue))));

    p.bossHealth      = std::max(0.05f, sConfig.GetFloatDefault((prefix + "Boss.Health").c_str(), defaults.bossHealth));
    p.bossDamage      = std::max(0.05f, sConfig.GetFloatDefault((prefix + "Boss.Damage").c_str(), defaults.bossDamage));
    p.bossMana        = std::max(0.05f, sConfig.GetFloatDefault((prefix + "Boss.Mana").c_str(), defaults.bossMana));
    p.bossArmor       = std::max(0.05f, sConfig.GetFloatDefault((prefix + "Boss.Armor").c_str(), defaults.bossArmor));
    p.bossCCDuration  = std::max(0.10f, sConfig.GetFloatDefault((prefix + "Boss.CCDuration").c_str(), defaults.bossCCDuration));
    p.bossAttackSpeed = std::max(0.25f, std::min(3.0f, sConfig.GetFloatDefault((prefix + "Boss.AttackSpeed").c_str(), defaults.bossAttackSpeed)));
    p.bossScale       = std::max(0.25f, std::min(3.0f, sConfig.GetFloatDefault((prefix + "Boss.Scale").c_str(), defaults.bossScale)));
    p.bossLevelMode   = ParseConfigLevelMode(prefix + "Boss.LevelMode", defaults.bossLevelMode);
    p.bossLevelValue  = static_cast<int16>(std::max(-50, std::min(75, sConfig.GetIntDefault((prefix + "Boss.LevelValue").c_str(), defaults.bossLevelValue))));

    p.xpMultiplier       = std::max(0.0f, sConfig.GetFloatDefault((prefix + "XP").c_str(), defaults.xpMultiplier));
    p.goldMultiplier     = std::max(0.0f, sConfig.GetFloatDefault((prefix + "Gold").c_str(), defaults.goldMultiplier));
    p.repMultiplier      = std::max(0.0f, sConfig.GetFloatDefault((prefix + "Rep").c_str(), defaults.repMultiplier));
    p.dropRateMultiplier = std::max(0.0f, sConfig.GetFloatDefault((prefix + "DropRate").c_str(), defaults.dropRateMultiplier));
    p.extraBossRolls     = static_cast<uint32>(std::max(0, sConfig.GetIntDefault((prefix + "ExtraBossRolls").c_str(), static_cast<int>(defaults.extraBossRolls))));
    p.minBonusQuality    = static_cast<uint32>(std::max(0, std::min(6, sConfig.GetIntDefault((prefix + "MinBonusQuality").c_str(), static_cast<int>(defaults.minBonusQuality)))));
    p.bonusTokenId       = static_cast<uint32>(std::max(0, sConfig.GetIntDefault((prefix + "BonusTokenId").c_str(), static_cast<int>(defaults.bonusTokenId))));
    p.bonusTokenCount    = static_cast<uint32>(std::max(0, sConfig.GetIntDefault((prefix + "BonusTokenCount").c_str(), static_cast<int>(defaults.bonusTokenCount))));
    p.respawnMultiplier  = std::max(0.10f, sConfig.GetFloatDefault((prefix + "Respawn").c_str(), defaults.respawnMultiplier));

    return p;
}

void AutoBalancePresetRegistry::LoadFromConfig()
{
    std::vector<AutoBalancePresetDefinition> loaded;
    std::unordered_map<uint8, size_t> indexMap;

    static constexpr uint8 kBuiltinPresetIds[] = { 0, 1, 2, 3, 10, 11 };
    for (uint8 const id : kBuiltinPresetIds)
    {
        AutoBalancePresetDefinition const defaults = MakeDefaultPreset(id);
        AutoBalancePresetDefinition preset = LoadPresetSlot(id, defaults);
        indexMap[id] = loaded.size();
        loaded.push_back(std::move(preset));
    }

    for (uint8 id = 4; id <= 9; ++id)
    {
        std::string const nameKey = AutoBalanceFormatting::StringFormat("AutoBalance.Preset.{}.Name", static_cast<uint32>(id));
        std::string const customName = SanitizeWireText(sConfig.GetStringDefault(nameKey.c_str(), ""), 32);
        if (customName.empty())
            continue;

        AutoBalancePresetDefinition defaults = MakeDefaultPreset(id);
        defaults.name = customName;
        defaults.key = NormalizeKey(customName, defaults.key);
        AutoBalancePresetDefinition preset = LoadPresetSlot(id, defaults);
        indexMap[id] = loaded.size();
        loaded.push_back(std::move(preset));
    }

    {
        std::unique_lock<std::shared_mutex> guard(m_lock);
        m_presets = std::move(loaded);
        m_indexById = std::move(indexMap);
    }

    sLog.outString("[AutoBalance] Loaded %u difficulty preset(s).", static_cast<uint32>(m_presets.size()));
}

std::vector<AutoBalancePresetDefinition> AutoBalancePresetRegistry::GetAllPresets() const
{
    std::shared_lock<std::shared_mutex> guard(m_lock);
    return m_presets;
}

bool AutoBalancePresetRegistry::GetPreset(uint8 id, AutoBalancePresetDefinition& out) const
{
    std::shared_lock<std::shared_mutex> guard(m_lock);
    auto it = m_indexById.find(id);
    if (it == m_indexById.end())
        return false;
    out = m_presets[it->second];
    return true;
}

AutoBalancePresetDefinition AutoBalancePresetRegistry::GetPresetOrDefault(uint8 id) const
{
    AutoBalancePresetDefinition out;
    if (GetPreset(id, out))
        return out;
    if (GetPreset(1, out))
        return out;
    return MakeDefaultPreset(1);
}

uint8 AutoBalancePresetRegistry::ClampMythicPlusRank(uint8 presetId, int rank)
{
    if (presetId != AB_MYTHIC_PLUS_PRESET_ID)
        return AB_MYTHIC_PLUS_MIN_RANK;

    if (rank < static_cast<int>(AB_MYTHIC_PLUS_MIN_RANK))
        return AB_MYTHIC_PLUS_MIN_RANK;
    if (rank > static_cast<int>(AB_MYTHIC_PLUS_MAX_RANK))
        return AB_MYTHIC_PLUS_MAX_RANK;
    return static_cast<uint8>(rank);
}

float AutoBalancePresetRegistry::GetMythicPlusRankMultiplier(uint8 presetId, uint8 rank)
{
    uint8 const clamped = ClampMythicPlusRank(presetId, rank);
    if (presetId != AB_MYTHIC_PLUS_PRESET_ID || clamped <= AB_MYTHIC_PLUS_MIN_RANK)
        return 1.0f;

    return static_cast<float>(std::pow(1.07, static_cast<double>(clamped - 1)));
}

AutoBalancePresetDefinition AutoBalancePresetRegistry::ApplyMythicPlusRank(AutoBalancePresetDefinition preset, uint8 rank)
{
    float const mult = GetMythicPlusRankMultiplier(preset.id, rank);
    if (mult != 1.0f)
    {
        preset.mobHealth  *= mult;
        preset.mobDamage  *= mult;
        preset.bossHealth *= mult;
        preset.bossDamage *= mult;
    }
    return preset;
}

AutoBalancePresetDefinition AutoBalancePresetRegistry::GetRankedPresetOrDefault(uint8 id, uint8 rank) const
{
    return ApplyMythicPlusRank(GetPresetOrDefault(id), rank);
}

bool AutoBalancePresetRegistry::FindPresetByIdOrKey(std::string const& token, AutoBalancePresetDefinition& out) const
{
    std::string trimmed = SanitizeWireText(token, 32);
    if (trimmed.empty())
        return false;

    bool allDigits = true;
    for (unsigned char c : trimmed)
    {
        if (!std::isdigit(c))
        {
            allDigits = false;
            break;
        }
    }

    if (allDigits)
    {
        unsigned long const parsed = std::strtoul(trimmed.c_str(), nullptr, 10);
        if (parsed <= 255ul && GetPreset(static_cast<uint8>(parsed), out))
            return true;
    }

    std::string const lower = ToLowerAscii(trimmed);
    {
        std::shared_lock<std::shared_mutex> guard(m_lock);
        for (AutoBalancePresetDefinition const& preset : m_presets)
        {
            if (ToLowerAscii(preset.key) == lower || ToLowerAscii(preset.name) == lower)
            {
                out = preset;
                return true;
            }
        }
    }

    // Friendly CLI aliases (only reached if no preset explicitly owns that key/name)
    uint8 aliasId = 255;
    if (lower == "easy" || lower == "story")
        aliasId = 0;
    else if (lower == "normal")
        aliasId = 1;
    else if (lower == "hard")
        aliasId = 2;
    else if (lower == "m+" || lower == "mythic-plus" || lower == "mythic_plus")
        aliasId = 11;

    if (aliasId != 255 && GetPreset(aliasId, out))
        return true;

    return false;
}

bool AutoBalancePresetRegistry::IsValidPresetId(uint8 id) const
{
    std::shared_lock<std::shared_mutex> guard(m_lock);
    return m_indexById.find(id) != m_indexById.end();
}

std::string AutoBalancePresetRegistry::SanitizeWireText(std::string const& input, size_t maxLen)
{
    std::string out;
    out.reserve(std::min(input.size(), maxLen));
    for (unsigned char c : input)
    {
        if (c == '|' || c == '\t' || c == '\r' || c == '\n')
            out.push_back(' ');
        else if (c >= 0x20)
            out.push_back(static_cast<char>(c));

        if (out.size() >= maxLen)
            break;
    }

    size_t const first = out.find_first_not_of(' ');
    if (first == std::string::npos)
        return std::string();
    size_t const last = out.find_last_not_of(' ');
    return out.substr(first, last - first + 1);
}

char const* AutoBalancePresetRegistry::LevelModeToString(int8 mode)
{
    switch (mode)
    {
        case -1:
            return "preset";
        case AB_LEVEL_MODE_INHERIT:
            return "inherit";
        case AB_LEVEL_MODE_OFFSET:
            return "offset";
        case AB_LEVEL_MODE_FIXED:
            return "fixed";
        case AB_LEVEL_MODE_PLAYER:
            return "player";
        default:
            return "unknown";
    }
}

bool AutoBalancePresetRegistry::ParseLevelMode(std::string const& token, int8& outMode, bool allowUnset)
{
    std::string const lower = ToLowerAscii(SanitizeWireText(token, 16));
    if (lower.empty())
        return false;

    if (allowUnset && (lower == "preset" || lower == "unset" || lower == "-1" || lower == "255"))
    {
        outMode = -1;
        return true;
    }
    if (lower == "inherit" || lower == "0")
    {
        outMode = AB_LEVEL_MODE_INHERIT;
        return true;
    }
    if (lower == "offset" || lower == "1")
    {
        outMode = AB_LEVEL_MODE_OFFSET;
        return true;
    }
    if (lower == "fixed" || lower == "2")
    {
        outMode = AB_LEVEL_MODE_FIXED;
        return true;
    }
    if (lower == "player" || lower == "3")
    {
        outMode = AB_LEVEL_MODE_PLAYER;
        return true;
    }
    return false;
}
