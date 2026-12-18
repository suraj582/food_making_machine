-- Development-only sample records. Every visible record is labeled DEMO ONLY.
-- Safe to re-run; does not create active preparations or machine telemetry.
BEGIN;

INSERT INTO machines(id, machine_key, name, serial_number, enabled) VALUES
('d0000000-0000-4000-8000-000000000001','demo-kitchen-01','DEMO ONLY · Kitchen Unit A','DEMO-SN-001',true),
('d0000000-0000-4000-8000-000000000002','demo-kitchen-02','DEMO ONLY · Kitchen Unit B','DEMO-SN-002',true)
ON CONFLICT (machine_key) DO UPDATE SET name=EXCLUDED.name, serial_number=EXCLUDED.serial_number, enabled=true;

INSERT INTO foods(id,food_key,name,description,category,image_url,available) VALUES
('d1000000-0000-4000-8000-000000000001','demo-saffron-rice','DEMO ONLY · Saffron Rice Bowl','Illustrative menu item for preview only. Not a validated recipe.','Rice bowls','asset:assets/demo/saffron_rice.png',true),
('d1000000-0000-4000-8000-000000000002','demo-garden-noodles','DEMO ONLY · Garden Herb Noodles','Illustrative menu item for preview only. Not a validated recipe.','Noodles','asset:assets/demo/garden_noodles.png',true),
('d1000000-0000-4000-8000-000000000003','demo-berry-pancakes','DEMO ONLY · Berry Pancakes','Illustrative menu item for preview only. Not a validated recipe.','Breakfast','asset:assets/demo/berry_pancakes.png',true),
('d1000000-0000-4000-8000-000000000004','demo-tomato-soup','DEMO ONLY · Tomato Soup & Toast','Illustrative menu item for preview only. Not a validated recipe.','Soups','asset:assets/demo/tomato_soup.png',true)
ON CONFLICT (food_key) DO UPDATE SET name=EXCLUDED.name,description=EXCLUDED.description,category=EXCLUDED.category,image_url=EXCLUDED.image_url,available=true;

INSERT INTO recipes(id,recipe_key,food_id,machine_id,approved,configuration,estimated_preparation_seconds)
SELECT v.id::uuid,v.recipe_key,f.id,m.id,true,'{"demo_only":true,"instructions":"Preview metadata only. Not validated for machine use."}'::jsonb,v.seconds
FROM (VALUES
('d2000000-0000-4000-8000-000000000001','demo-rice-v1','demo-saffron-rice','demo-kitchen-01',540),
('d2000000-0000-4000-8000-000000000002','demo-noodles-v1','demo-garden-noodles','demo-kitchen-01',660),
('d2000000-0000-4000-8000-000000000003','demo-pancakes-v1','demo-berry-pancakes','demo-kitchen-02',480),
('d2000000-0000-4000-8000-000000000004','demo-soup-v1','demo-tomato-soup','demo-kitchen-02',420)
) AS v(id,recipe_key,food_key,machine_key,seconds)
JOIN foods f ON f.food_key=v.food_key JOIN machines m ON m.machine_key=v.machine_key
ON CONFLICT (recipe_key) DO UPDATE SET food_id=EXCLUDED.food_id,machine_id=EXCLUDED.machine_id,approved=true,configuration=EXCLUDED.configuration,estimated_preparation_seconds=EXCLUDED.estimated_preparation_seconds;

INSERT INTO preparation_sessions(id,machine_id,food_id,recipe_id,requested_by,status,started_at,completed_at,result,created_at,updated_at)
SELECT v.id::uuid,m.id,f.id,r.id,u.id,v.status,now()-(v.hours||' hours')::interval,
       CASE WHEN v.status='completed' THEN now()-(v.hours||' hours')::interval+make_interval(secs=>v.seconds) ELSE NULL END,
       '{"demo_only":true,"note":"Historical preview record; no machine command was sent."}'::jsonb,
       now()-(v.hours||' hours')::interval,CASE WHEN v.status='completed' THEN now()-(v.hours||' hours')::interval+make_interval(secs=>v.seconds) ELSE now()-(v.hours||' hours')::interval END
FROM (VALUES
('d3000000-0000-4000-8000-000000000001','demo-kitchen-01','demo-saffron-rice','demo-rice-v1','completed',7,540),
('d3000000-0000-4000-8000-000000000002','demo-kitchen-01','demo-garden-noodles','demo-noodles-v1','completed',29,660),
('d3000000-0000-4000-8000-000000000003','demo-kitchen-02','demo-berry-pancakes','demo-pancakes-v1','cancelled',54,480),
('d3000000-0000-4000-8000-000000000004','demo-kitchen-02','demo-tomato-soup','demo-soup-v1','completed',83,420)
) AS v(id,machine_key,food_key,recipe_key,status,hours,seconds)
JOIN machines m ON m.machine_key=v.machine_key JOIN foods f ON f.food_key=v.food_key JOIN recipes r ON r.recipe_key=v.recipe_key
LEFT JOIN users u ON u.username='admin'
ON CONFLICT (id) DO UPDATE SET status=EXCLUDED.status,result=EXCLUDED.result,started_at=EXCLUDED.started_at,completed_at=EXCLUDED.completed_at,updated_at=EXCLUDED.updated_at;

INSERT INTO preparation_events(id,preparation_id,event_type,event_data,occurred_at)
SELECT v.id::uuid,p.id,v.event_type,'{"demo_only":true,"message":"Historical sample event. No device communication occurred."}'::jsonb,COALESCE(p.completed_at,p.started_at)
FROM (VALUES
('d4000000-0000-4000-8000-000000000001','d3000000-0000-4000-8000-000000000001','demo_completed'),
('d4000000-0000-4000-8000-000000000002','d3000000-0000-4000-8000-000000000002','demo_completed'),
('d4000000-0000-4000-8000-000000000003','d3000000-0000-4000-8000-000000000003','demo_cancelled'),
('d4000000-0000-4000-8000-000000000004','d3000000-0000-4000-8000-000000000004','demo_completed')
) AS v(id,preparation_id,event_type)
JOIN preparation_sessions p ON p.id=v.preparation_id::uuid
ON CONFLICT (id) DO NOTHING;

INSERT INTO notifications(id,user_id,machine_id,event_type,title,message,created_at)
SELECT v.id::uuid,u.id,m.id,v.event_type,v.title,v.message,now()-(v.hours||' hours')::interval
FROM (VALUES
('d5000000-0000-4000-8000-000000000001','demo-kitchen-01','demo_welcome','DEMO ONLY · Preview data loaded','Sample catalog, history, and machine identities are ready for UI review.',1),
('d5000000-0000-4000-8000-000000000002','demo-kitchen-02','demo_safety','DEMO ONLY · Machine control disabled','These sample records do not represent live hardware. No commands can be sent.',2),
('d5000000-0000-4000-8000-000000000003','demo-kitchen-01','demo_catalog','DEMO ONLY · Menu preview','Images and recipes are illustrative placeholders for the application preview.',5)
) AS v(id,machine_key,event_type,title,message,hours)
JOIN machines m ON m.machine_key=v.machine_key LEFT JOIN users u ON u.username='admin'
ON CONFLICT (id) DO UPDATE SET user_id=EXCLUDED.user_id,machine_id=EXCLUDED.machine_id,event_type=EXCLUDED.event_type,title=EXCLUDED.title,message=EXCLUDED.message,created_at=EXCLUDED.created_at;

COMMIT;
