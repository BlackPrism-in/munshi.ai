-- Fix the Supabase advisor warning "function search path mutable" on bump_usage (part 1).
alter function public.bump_usage(text, text, numeric) set search_path = '';
