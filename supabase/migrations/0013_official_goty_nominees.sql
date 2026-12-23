-- PS Tracker: Historical Official Game of the Year Nominees & Winners (2014-2026)
-- Kept strictly separate from public.game_of_the_year (user-selected Personal GOTY).
-- Read-only for clients; extendable for future years with simple SQL inserts.

CREATE TABLE IF NOT EXISTS public.official_goty_nominees (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    year INTEGER NOT NULL CHECK (year >= 2014),
    game_id TEXT NOT NULL CHECK (char_length(game_id) >= 1),
    game_title TEXT NOT NULL CHECK (char_length(game_title) >= 1),
    is_official_winner BOOLEAN NOT NULL DEFAULT false,
    award_category TEXT NOT NULL DEFAULT 'Game of the Year',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_official_goty_nominee_year_title UNIQUE (year, game_title, award_category)
);

-- Enforce at most one official winner per year & category.
CREATE UNIQUE INDEX IF NOT EXISTS uq_official_goty_single_winner
    ON public.official_goty_nominees (year, award_category)
    WHERE is_official_winner = true;

CREATE INDEX IF NOT EXISTS idx_official_goty_year ON public.official_goty_nominees (year DESC);

ALTER TABLE public.official_goty_nominees ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Public read official goty nominees" ON public.official_goty_nominees;
CREATE POLICY "Public read official goty nominees" ON public.official_goty_nominees
    FOR SELECT TO anon, authenticated
    USING (true);

-- Seed initial historical dataset (idempotent).
INSERT INTO public.official_goty_nominees (year, game_id, game_title, is_official_winner, award_category) VALUES
-- 2014
(2014, 'tga_2014_dragon_age_inquisition', 'Dragon Age: Inquisition', true, 'Game of the Year'),
(2014, 'tga_2014_bayonetta_2', 'Bayonetta 2', false, 'Game of the Year'),
(2014, 'tga_2014_dark_souls_ii', 'Dark Souls II', false, 'Game of the Year'),
(2014, 'tga_2014_hearthstone', 'Hearthstone', false, 'Game of the Year'),
(2014, 'tga_2014_middle_earth_shadow_of_mordor', 'Middle-earth: Shadow of Mordor', false, 'Game of the Year'),
-- 2015
(2015, 'tga_2015_the_witcher_3_wild_hunt', 'The Witcher 3: Wild Hunt', true, 'Game of the Year'),
(2015, 'tga_2015_bloodborne', 'Bloodborne', false, 'Game of the Year'),
(2015, 'tga_2015_fallout_4', 'Fallout 4', false, 'Game of the Year'),
(2015, 'tga_2015_metal_gear_solid_v_the_phantom_pain', 'Metal Gear Solid V: The Phantom Pain', false, 'Game of the Year'),
(2015, 'tga_2015_super_mario_maker', 'Super Mario Maker', false, 'Game of the Year'),
-- 2016
(2016, 'tga_2016_overwatch', 'Overwatch', true, 'Game of the Year'),
(2016, 'tga_2016_doom', 'Doom', false, 'Game of the Year'),
(2016, 'tga_2016_inside', 'Inside', false, 'Game of the Year'),
(2016, 'tga_2016_titanfall_2', 'Titanfall 2', false, 'Game of the Year'),
(2016, 'tga_2016_uncharted_4_a_thiefs_end', 'Uncharted 4: A Thief''s End', false, 'Game of the Year'),
-- 2017
(2017, 'tga_2017_the_legend_of_zelda_breath_of_the_wild', 'The Legend of Zelda: Breath of the Wild', true, 'Game of the Year'),
(2017, 'tga_2017_horizon_zero_dawn', 'Horizon Zero Dawn', false, 'Game of the Year'),
(2017, 'tga_2017_persona_5', 'Persona 5', false, 'Game of the Year'),
(2017, 'tga_2017_playerunknowns_battlegrounds', 'PlayerUnknown''s Battlegrounds', false, 'Game of the Year'),
(2017, 'tga_2017_super_mario_odyssey', 'Super Mario Odyssey', false, 'Game of the Year'),
-- 2018
(2018, 'tga_2018_god_of_war', 'God of War', true, 'Game of the Year'),
(2018, 'tga_2018_assassins_creed_odyssey', 'Assassin''s Creed Odyssey', false, 'Game of the Year'),
(2018, 'tga_2018_celeste', 'Celeste', false, 'Game of the Year'),
(2018, 'tga_2018_marvels_spider_man', 'Marvel''s Spider-Man', false, 'Game of the Year'),
(2018, 'tga_2018_monster_hunter_world', 'Monster Hunter: World', false, 'Game of the Year'),
(2018, 'tga_2018_red_dead_redemption_2', 'Red Dead Redemption 2', false, 'Game of the Year'),
-- 2019
(2019, 'tga_2019_sekiro_shadows_die_twice', 'Sekiro: Shadows Die Twice', true, 'Game of the Year'),
(2019, 'tga_2019_control', 'Control', false, 'Game of the Year'),
(2019, 'tga_2019_death_stranding', 'Death Stranding', false, 'Game of the Year'),
(2019, 'tga_2019_resident_evil_2', 'Resident Evil 2', false, 'Game of the Year'),
(2019, 'tga_2019_the_outer_worlds', 'The Outer Worlds', false, 'Game of the Year'),
(2019, 'tga_2019_super_smash_bros_ultimate', 'Super Smash Bros. Ultimate', false, 'Game of the Year'),
-- 2020
(2020, 'tga_2020_the_last_of_us_part_ii', 'The Last of Us Part II', true, 'Game of the Year'),
(2020, 'tga_2020_animal_crossing_new_horizons', 'Animal Crossing: New Horizons', false, 'Game of the Year'),
(2020, 'tga_2020_doom_eternal', 'Doom Eternal', false, 'Game of the Year'),
(2020, 'tga_2020_final_fantasy_vii_remake', 'Final Fantasy VII Remake', false, 'Game of the Year'),
(2020, 'tga_2020_ghost_of_tsushima', 'Ghost of Tsushima', false, 'Game of the Year'),
(2020, 'tga_2020_hades', 'Hades', false, 'Game of the Year'),
-- 2021
(2021, 'tga_2021_it_takes_two', 'It Takes Two', true, 'Game of the Year'),
(2021, 'tga_2021_deathloop', 'Deathloop', false, 'Game of the Year'),
(2021, 'tga_2021_metroid_dread', 'Metroid Dread', false, 'Game of the Year'),
(2021, 'tga_2021_psychonauts_2', 'Psychonauts 2', false, 'Game of the Year'),
(2021, 'tga_2021_ratchet_clank_rift_apart', 'Ratchet & Clank: Rift Apart', false, 'Game of the Year'),
(2021, 'tga_2021_resident_evil_village', 'Resident Evil Village', false, 'Game of the Year'),
-- 2022
(2022, 'tga_2022_elden_ring', 'Elden Ring', true, 'Game of the Year'),
(2022, 'tga_2022_a_plague_tale_requiem', 'A Plague Tale: Requiem', false, 'Game of the Year'),
(2022, 'tga_2022_god_of_war_ragnarok', 'God of War Ragnarök', false, 'Game of the Year'),
(2022, 'tga_2022_horizon_forbidden_west', 'Horizon Forbidden West', false, 'Game of the Year'),
(2022, 'tga_2022_stray', 'Stray', false, 'Game of the Year'),
(2022, 'tga_2022_xenoblade_chronicles_3', 'Xenoblade Chronicles 3', false, 'Game of the Year'),
-- 2023
(2023, 'tga_2023_baldurs_gate_3', 'Baldur''s Gate 3', true, 'Game of the Year'),
(2023, 'tga_2023_alan_wake_2', 'Alan Wake 2', false, 'Game of the Year'),
(2023, 'tga_2023_marvels_spider_man_2', 'Marvel''s Spider-Man 2', false, 'Game of the Year'),
(2023, 'tga_2023_resident_evil_4', 'Resident Evil 4', false, 'Game of the Year'),
(2023, 'tga_2023_super_mario_bros_wonder', 'Super Mario Bros. Wonder', false, 'Game of the Year'),
(2023, 'tga_2023_the_legend_of_zelda_tears_of_the_kingdom', 'The Legend of Zelda: Tears of the Kingdom', false, 'Game of the Year'),
-- 2024
(2024, 'tga_2024_astro_bot', 'Astro Bot', true, 'Game of the Year'),
(2024, 'tga_2024_balatro', 'Balatro', false, 'Game of the Year'),
(2024, 'tga_2024_black_myth_wukong', 'Black Myth: Wukong', false, 'Game of the Year'),
(2024, 'tga_2024_elden_ring_shadow_of_the_erdtree', 'Elden Ring: Shadow of the Erdtree', false, 'Game of the Year'),
(2024, 'tga_2024_final_fantasy_vii_rebirth', 'Final Fantasy VII Rebirth', false, 'Game of the Year'),
(2024, 'tga_2024_metaphor_refantazio', 'Metaphor: ReFantazio', false, 'Game of the Year'),
-- 2025
(2025, 'tga_2025_clair_obscur_expedition_33', 'Clair Obscur: Expedition 33', true, 'Game of the Year'),
(2025, 'tga_2025_death_stranding_2_on_the_beach', 'Death Stranding 2: On the Beach', false, 'Game of the Year'),
(2025, 'tga_2025_donkey_kong_bananza', 'Donkey Kong Bananza', false, 'Game of the Year'),
(2025, 'tga_2025_hades_ii', 'Hades II', false, 'Game of the Year'),
(2025, 'tga_2025_hollow_knight_silksong', 'Hollow Knight: Silksong', false, 'Game of the Year'),
(2025, 'tga_2025_kingdom_come_deliverance_ii', 'Kingdom Come: Deliverance II', false, 'Game of the Year'),
-- 2026
(2026, 'tga_2026_grand_theft_auto_vi', 'Grand Theft Auto VI', true, 'Game of the Year'),
(2026, 'tga_2026_007_first_light', '007 First Light', false, 'Game of the Year'),
(2026, 'tga_2026_control_resonant', 'Control Resonant', false, 'Game of the Year'),
(2026, 'tga_2026_the_legend_of_zelda_ocarina_of_time', 'The Legend of Zelda: Ocarina of Time', false, 'Game of the Year'),
(2026, 'tga_2026_phantom_blade_zero', 'Phantom Blade Zero', false, 'Game of the Year'),
(2026, 'tga_2026_resident_evil_requiem', 'Resident Evil Requiem', false, 'Game of the Year')
ON CONFLICT (year, game_title, award_category) DO NOTHING;

GRANT SELECT ON TABLE public.official_goty_nominees TO anon, authenticated;
GRANT ALL ON TABLE public.official_goty_nominees TO service_role;

NOTIFY pgrst, 'reload schema';
