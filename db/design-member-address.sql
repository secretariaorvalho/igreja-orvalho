begin;
alter table public.membros add column if not exists endereco_numero text check (char_length(endereco_numero)<=20);
alter table public.membros add column if not exists endereco_bairro text check (char_length(endereco_bairro)<=120);
alter table public.membros add column if not exists endereco_cidade text check (char_length(endereco_cidade)<=120);
alter table public.membros add column if not exists endereco_uf text check (char_length(endereco_uf)<=30);
alter table public.membros add column if not exists endereco_pais text check (char_length(endereco_pais)<=120);
commit;
