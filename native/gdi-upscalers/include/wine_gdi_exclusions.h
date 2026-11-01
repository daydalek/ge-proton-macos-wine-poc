/* SPDX-License-Identifier: LGPL-2.1-or-later */
#ifndef WINE_GDI_EXCLUSIONS_H
#define WINE_GDI_EXCLUSIONS_H
#include <ctype.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>

#define WGDI_EXCLUSION_LIMIT 16
struct wgdi_exclusion { unsigned x, y, width, height; };
struct wgdi_exclusions { unsigned count, relative; struct wgdi_exclusion rects[WGDI_EXCLUSION_LIMIT]; };

/* Source pixels, top-left origin. Invalid input disables the entire mask. */
static inline int wgdi_parse_exclusions(const char *text, struct wgdi_exclusions *mask)
{
    struct wgdi_exclusions parsed = {0, 0, {{0, 0, 0, 0}}};
    *mask = parsed;
    if (!text) return 1;
    if (!strncmp(text, "relative:", 9)) { parsed.relative = 1; text += 9; }
    while (*text)
    {
        long values[4]; unsigned i;
        while (isspace((unsigned char)*text)) ++text;
        if (!*text) break;
        if (parsed.count == WGDI_EXCLUSION_LIMIT) return 0;
        for (i = 0; i < 4; ++i)
        {
            char *end;
            values[i] = strtol(text, &end, 10);
            if (text == end || values[i] < 0 || values[i] > (parsed.relative ? 10000 : 8192)) return 0;
            text = end;
            while (isspace((unsigned char)*text)) ++text;
            if (i < 3) { if (*text != ',') return 0; ++text; }
        }
        if (!values[2] || !values[3] || values[0] + values[2] > (parsed.relative ? 10000 : 8192) || values[1] + values[3] > (parsed.relative ? 10000 : 8192))
            return 0;
        parsed.rects[parsed.count++] = (struct wgdi_exclusion){
            (unsigned)values[0], (unsigned)values[1], (unsigned)values[2], (unsigned)values[3]};
        if (*text && *text != ';') return 0;
        if (*text) ++text;
    }
    *mask = parsed;
    return 1;
}

/* Resolve a saved relative selection against the current game surface. */
static inline void wgdi_resolve_exclusions(struct wgdi_exclusions *mask, unsigned width, unsigned height)
{
    unsigned i;
    if (!mask->relative) return;
    for (i = 0; i < mask->count; ++i)
    {
        struct wgdi_exclusion *r = &mask->rects[i];
        unsigned right = ((r->x + r->width) * width + 9999) / 10000;
        unsigned bottom = ((r->y + r->height) * height + 9999) / 10000;
        r->x = r->x * width / 10000; r->y = r->y * height / 10000;
        r->width = right - r->x; r->height = bottom - r->y;
    }
    mask->relative = 0;
}

/* A game profile overrides the legacy bottle mask, including an empty profile.
 * Both presenter and helper re-read it so selections take effect immediately. */
static inline int wgdi_load_exclusions(struct wgdi_exclusions *mask, unsigned width, unsigned height)
{
    const char *mode = getenv("WINE_GDI_UPSCALER_PICK");
    const char *path = getenv("WINE_GDI_UPSCALER_EXCLUDE_PROFILE");
    int valid;
    if (mode && !strcmp(mode, "off")) return wgdi_parse_exclusions(NULL, mask);
    if (path && *path)
    {
        FILE *file = fopen(path, "r");
        if (file)
        {
            char line[4096]; int found = 0;
            while (fgets(line, sizeof(line), file))
                if (line[0] != '#') { found = 1; break; }
            fclose(file);
            valid = wgdi_parse_exclusions(found ? line : "", mask);
            wgdi_resolve_exclusions(mask, width, height);
            return valid;
        }
    }
    valid = wgdi_parse_exclusions(getenv("WINE_GDI_UPSCALER_EXCLUDE"), mask);
    wgdi_resolve_exclusions(mask, width, height);
    return valid;
}

static inline int wgdi_excluded_window(const struct wgdi_exclusions *mask,
    unsigned x, unsigned y, unsigned width, unsigned height)
{
    unsigned i;
    for (i = 0; i < mask->count; ++i)
    {
        const struct wgdi_exclusion *r = &mask->rects[i];
        if (x >= r->x && y >= r->y && x + width <= r->x + r->width && y + height <= r->y + r->height)
            return 1;
    }
    return 0;
}
#endif
