typedef struct Thing_t Thing;
struct Thing_t { int v; };
static Thing g_thing = {7};
static Thing *make_thing(void) { return &g_thing; }
static const Thing *make_const_thing(void) { return &g_thing; }
static char thing_flag(const Thing *t) { return (char)(t->v == 7); }
