-- Email/password Firebase users have no phone_number on the ID token.
ALTER TABLE users
  ALTER COLUMN phone DROP NOT NULL;
