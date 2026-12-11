-- A function body in dollar quotes: its semicolons stay inside.
CREATE FUNCTION note_length(note bigint) RETURNS int LANGUAGE plpgsql AS $$
BEGIN
    RETURN (SELECT length(body) FROM notes WHERE id = note);
END;
$$;
