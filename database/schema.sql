CREATE TABLE workspace (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    description TEXT,
    created_at DATETIME,
    updated_at DATETIME,
    last_opened_at DATETIME
);

CREATE TABLE module (
    id TEXT PRIMARY KEY,
    workspace_id TEXT NOT NULL,
    title TEXT NOT NULL,
    content TEXT,
    type TEXT,
    color TEXT,
    pinned INTEGER DEFAULT 0,
    sort_order INTEGER DEFAULT 0,
    created_at DATETIME,
    updated_at DATETIME,
    FOREIGN KEY (workspace_id) REFERENCES workspace(id) ON DELETE CASCADE
);

CREATE TABLE tag (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL UNIQUE
);

CREATE TABLE module_tag (
    module_id TEXT NOT NULL,
    tag_id TEXT NOT NULL,
    PRIMARY KEY (module_id, tag_id),
    FOREIGN KEY (module_id) REFERENCES module(id) ON DELETE CASCADE,
    FOREIGN KEY (tag_id) REFERENCES tag(id) ON DELETE CASCADE
);

CREATE TABLE module_relation (
    id TEXT PRIMARY KEY,
    source_module_id TEXT,
    target_module_id TEXT,
    relation_type TEXT,
    weight REAL DEFAULT 1,
    created_at DATETIME,
    FOREIGN KEY (source_module_id) REFERENCES module(id) ON DELETE CASCADE,
    FOREIGN KEY (target_module_id) REFERENCES module(id) ON DELETE CASCADE
);
