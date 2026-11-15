flowchart TD
    A["Client HTTP<br/>GET /api/tenant/team?search=marie"] --> B["Groupe api Laravel"]

    B --> C["Limitation de débit"]
    C --> D["EnsurePasswordReset"]
    D --> E{"EnsurePermission"}

    E -->|"anonyme"| E401["401 AUTHENTICATION_REQUIRED"]
    E -->|"rôle insuffisant"| E403["403 FORBIDDEN"]
    E -->|"OK"| F{"EnsureOption<br/>si la route l’a"}

    F -->|"option absente du forfait"| EOpt["403 OPTION_NOT_AVAILABLE"]
    F -->|"OK ou pas d’option"| G["ResourceController"]

    G --> H["Context::from requête<br/>qui agit, quel tenant"]
    G --> I["Criteria::from requête<br/>filtres, tri, pagination<br/>listes seulement"]
    G --> J["validate rules<br/>écritures seulement"]

    H --> K["ResourceService"]
    I --> K
    J --> K

    K --> L["Requête Eloquent<br/>déjà filtrée par tenant"]
    L --> M["Modèle + BelongsToTenant"]
    M --> N["ApiController"]

    N --> OK["200 / 201<br/>{ data, meta? }"]
    K -->|"NotFound, Conflict, RuleViolation"| ERR["4xx<br/>{ error: code, message }"]
