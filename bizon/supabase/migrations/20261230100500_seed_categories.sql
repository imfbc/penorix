-- 6/6  Starter industry list (generic; edit later from the admin screen).

do $$
declare
  v_parent uuid;
  v_group  record;
  v_order  integer := 0;
begin
  for v_group in
    select * from (values
      ('food-beverage',   'Food & Beverage',         '식품·음료', array[
         ['snacks','Snacks','과자·스낵'], ['beverages','Beverages','음료'],
         ['fresh-produce','Fresh Produce','신선식품'], ['packaged-food','Packaged Food','가공식품']]),
      ('apparel-textiles','Apparel & Textiles',      '의류·섬유', array[
         ['clothing','Clothing','의류'], ['footwear','Footwear','신발'],
         ['fabrics','Fabrics & Yarn','원단·원사'], ['fashion-accessories','Fashion Accessories','패션 잡화']]),
      ('electronics',     'Electronics',             '전자제품', array[
         ['consumer-electronics','Consumer Electronics','가전·소비자 전자'], ['components','Components','전자 부품'],
         ['lighting','Lighting','조명'], ['batteries','Batteries & Power','배터리·전원']]),
      ('home-living',     'Home & Living',           '생활·가정용품', array[
         ['furniture','Furniture','가구'], ['kitchenware','Kitchenware','주방용품'],
         ['home-decor','Home Decor','인테리어 소품'], ['cleaning','Cleaning Supplies','청소용품']]),
      ('health-beauty',   'Health & Beauty',         '건강·뷰티', array[
         ['cosmetics','Cosmetics & Skincare','화장품·스킨케어'], ['personal-care','Personal Care','개인 위생용품'],
         ['supplements','Supplements','건강기능식품'], ['medical-supplies','Medical Supplies','의료용품']]),
      ('industrial',      'Industrial & Machinery',  '산업·기계', array[
         ['machinery','Machinery','기계'], ['tools','Tools & Hardware','공구·철물'],
         ['safety','Safety Equipment','안전용품'], ['electrical','Electrical Equipment','전기 설비']]),
      ('construction',    'Construction Materials',  '건설·건축자재', array[
         ['building-materials','Building Materials','건축 자재'], ['flooring','Flooring & Tiles','바닥재·타일'],
         ['plumbing','Plumbing','배관·설비'], ['metals','Metals & Steel','금속·철강']]),
      ('packaging-print', 'Packaging & Printing',    '포장·인쇄', array[
         ['packaging','Packaging Materials','포장재'], ['labels','Labels & Printing','라벨·인쇄'],
         ['paper','Paper Products','종이 제품']]),
      ('agriculture',     'Agriculture',             '농업', array[
         ['crops','Crops & Grains','곡물·작물'], ['livestock','Livestock & Seafood','축산·수산'],
         ['agri-inputs','Fertilizer & Inputs','비료·농자재']]),
      ('automotive',      'Automotive',              '자동차·부품', array[
         ['auto-parts','Auto Parts','자동차 부품'], ['accessories','Accessories','자동차 용품'],
         ['tires','Tires & Wheels','타이어·휠']]),
      ('chemicals',       'Chemicals & Plastics',    '화학·플라스틱', array[
         ['plastics','Plastics & Resins','플라스틱·수지'], ['industrial-chemicals','Industrial Chemicals','산업용 화학'],
         ['rubber','Rubber Products','고무 제품']]),
      ('office-stationery','Office & Stationery',    '사무·문구', array[
         ['stationery','Stationery','문구'], ['office-supplies','Office Supplies','사무용품'],
         ['gifts','Gifts & Promotional','선물·판촉물']])
    ) as t(slug, name_en, name_ko, children)
  loop
    v_order := v_order + 10;
    insert into public.categories (slug, name_en, name_ko, sort_order)
    values (v_group.slug, v_group.name_en, v_group.name_ko, v_order)
    on conflict (slug) do nothing;
    select id into v_parent from public.categories where slug = v_group.slug;

    for i in 1 .. array_length(v_group.children, 1) loop
      insert into public.categories (parent_id, slug, name_en, name_ko, sort_order)
      values (v_parent,
              v_group.slug || '-' || v_group.children[i][1],
              v_group.children[i][2], v_group.children[i][3], i * 10)
      on conflict (slug) do nothing;
    end loop;
  end loop;
end;
$$;
