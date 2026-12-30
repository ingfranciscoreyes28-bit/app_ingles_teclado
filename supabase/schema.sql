-- ============================================================================
-- Keyla Clone - Esquema de Base de Datos para Supabase (PostgreSQL)
-- Ejecuta este archivo completo en el SQL Editor de tu proyecto Supabase.
-- ============================================================================

-- 1. Ajustes del usuario (reemplaza App Groups para que la App y el Teclado
--    compartan configuracion usando tu cuenta gratuita de Apple ID)
create table if not exists public.user_settings (
    id int primary key default 1 check (id = 1),
    source_lang text not null default 'es',
    target_lang text not null default 'en',
    auto_save_on_tap boolean not null default true,
    updated_at timestamptz not null default now()
);

insert into public.user_settings (id, source_lang, target_lang, auto_save_on_tap)
values (1, 'es', 'en', true)
on conflict (id) do nothing;

-- 2. Cache de traducciones (evita gastar llamadas a Gemini en frases repetidas)
create table if not exists public.translation_cache (
    id bigserial primary key,
    cache_key text unique not null,
    source_text text not null,
    source_lang text not null,
    target_lang text not null,
    translated_text text not null,
    words jsonb not null default '[]'::jsonb,
    hit_count int not null default 1,
    created_at timestamptz not null default now(),
    last_used_at timestamptz not null default now()
);

create index if not exists idx_translation_cache_key on public.translation_cache (cache_key);

-- 3. Vocabulario guardado al tocar palabras en la barra del teclado
create table if not exists public.saved_words (
    id uuid primary key default gen_random_uuid(),
    source_word text not null,
    target_word text not null,
    source_lang text not null default 'es',
    target_lang text not null default 'en',
    context_source text not null default '',
    context_target text not null default '',
    mastery_level int not null default 0,      -- 0 = nueva, sube al deslizar derecha, baja a izquierda
    times_reviewed int not null default 0,
    last_reviewed_at timestamptz,
    created_at timestamptz not null default now()
);

-- Evita duplicados exactos del mismo par de palabras en el mismo idioma
create unique index if not exists idx_saved_words_unique_pair
    on public.saved_words (lower(source_word), lower(target_word), source_lang, target_lang);

create index if not exists idx_saved_words_mastery
    on public.saved_words (mastery_level asc, last_reviewed_at asc nulls first);
