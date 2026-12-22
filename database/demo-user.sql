-- Demo login for the lab only: admin_vp / admin_vp
INSERT IGNORE INTO role (id, name) VALUES (1, 'ROLE_USER');
INSERT IGNORE INTO user (id, username, userEmail, password)
VALUES (4, 'admin_vp', 'admin@visualpathit.com', '$2a$11$DSEIKJNrgPjG.iCYUwErvOkREtC67mqzQ.ogkZbc/KOW1OPOpZfY6');
INSERT IGNORE INTO user_role (user_id, role_id) VALUES (4, 1);
