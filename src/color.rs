//! Derives the five theme colors from a wallpaper, working in OKLCH.
use image::DynamicImage;

const BINS: usize = 24;
const STEP: f32 = 360.0 / BINS as f32;

#[derive(Clone, Copy)]
struct Lch {
    l: f32,
    c: f32,
    h: f32,
}

fn linear(v: u8) -> f32 {
    let x = f32::from(v) / 255.0;
    if x <= 0.04045 {
        x / 12.92
    } else {
        ((x + 0.055) / 1.055).powf(2.4)
    }
}

fn from_rgb([r, g, b]: [u8; 3]) -> Lch {
    let [r, g, b] = [linear(r), linear(g), linear(b)];
    let l = (0.412_221_46 * r + 0.536_332_55 * g + 0.051_445_995 * b).cbrt();
    let m = (0.211_903_5 * r + 0.680_699_5 * g + 0.107_396_96 * b).cbrt();
    let s = (0.088_302_46 * r + 0.281_718_85 * g + 0.629_978_7 * b).cbrt();
    let a = 1.977_998_5 * l - 2.428_592_2 * m + 0.450_593_7 * s;
    let k = 0.025_904_037 * l + 0.782_771_77 * m - 0.808_675_77 * s;
    Lch {
        l: 0.210_454_26 * l + 0.793_617_8 * m - 0.004_072_047 * s,
        c: a.hypot(k),
        h: k.atan2(a).to_degrees().rem_euclid(360.0),
    }
}

fn to_rgb(mut x: Lch) -> [u8; 3] {
    // Give up chroma, never lightness or hue, until the color fits in sRGB.
    loop {
        let (k, a) = x.h.to_radians().sin_cos();
        let (a, k) = (a * x.c, k * x.c);
        let l = (x.l + 0.396_337_78 * a + 0.215_803_76 * k).powi(3);
        let m = (x.l - 0.105_561_346 * a - 0.063_854_17 * k).powi(3);
        let s = (x.l - 0.089_484_18 * a - 1.291_485_5 * k).powi(3);
        let rgb = [
            4.076_741_7 * l - 3.307_711_6 * m + 0.230_969_94 * s,
            -1.268_438 * l + 2.609_757_4 * m - 0.341_319_38 * s,
            -0.004_196_086_3 * l - 0.703_418_6 * m + 1.707_614_7 * s,
        ];
        if x.c <= 0.001 || rgb.iter().all(|v| (-0.0005..=1.0005).contains(v)) {
            return rgb.map(|v| {
                let v = v.clamp(0.0, 1.0);
                let v = if v <= 0.003_130_8 {
                    v * 12.92
                } else {
                    1.055 * v.powf(1.0 / 2.4) - 0.055
                };
                (v * 255.0).round() as u8
            });
        }
        x.c = (x.c - 0.004).max(0.0);
    }
}

fn luminance([r, g, b]: [u8; 3]) -> f32 {
    0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
}

/// Whether a palette puts dark text on a light background.
pub fn is_light(bg: [u8; 3], text: [u8; 3]) -> bool {
    luminance(bg) > luminance(text)
}

pub fn contrast(a: [u8; 3], b: [u8; 3]) -> f32 {
    let (a, b) = (luminance(a), luminance(b));
    (a.max(b) + 0.05) / (a.min(b) + 0.05)
}

fn apart(a: f32, b: f32) -> f32 {
    let d = (a - b).abs() % 360.0;
    d.min(360.0 - d)
}

/// Moves lightness away from `bg` until the color is readable on it.
fn readable(mut x: Lch, bg: [u8; 3], ratio: f32) -> [u8; 3] {
    // Above this luminance black stands out more than white.
    let (step, end) = if luminance(bg) > 0.179 {
        (-0.01, 0.0)
    } else {
        (0.01, 1.0)
    };
    loop {
        let rgb = to_rgb(x);
        if contrast(rgb, bg) >= ratio || x.l == end {
            return rgb;
        }
        x.l = (x.l + step).clamp(0.0, 1.0);
    }
}

pub fn rgb(hex: &str) -> Result<[u8; 3], std::num::ParseIntError> {
    let [_, r, g, b] = u32::from_str_radix(hex.trim_start_matches('#'), 16)?.to_be_bytes();
    Ok([r, g, b])
}

/// The color itself where it can be read on `bg`, otherwise the nearest one that can.
pub fn legible(c: [u8; 3], bg: [u8; 3]) -> [u8; 3] {
    if contrast(c, bg) >= 4.5 {
        c
    } else {
        readable(from_rgb(c), bg, 4.5)
    }
}

/// The sixteen terminal colors of a theme. Programs rely on their names, so red stays red, and
/// they print "white" on the background, so 7 and 15 are text on a light theme too.
pub fn terminal([bg, raised, text, accent, second]: [[u8; 3]; 5]) -> [[u8; 3]; 16] {
    let light = is_light(bg, text);
    let fade = |part: f32| {
        let c = std::array::from_fn(|i| {
            let (from, to) = (f32::from(text[i]), f32::from(bg[i]));
            (from + (to - from) * part).round() as u8
        });
        legible(c, bg)
    };
    // An accent of the theme stands in for the color it is close to. The hues are more than
    // 50 degrees apart, so it never stands in for two.
    let [red, green, yellow, blue, magenta, cyan] =
        [25.0, 145.0, 95.0, 255.0, 325.0, 200.0].map(|h| {
            [accent, second]
                .into_iter()
                .find(|c| {
                    let x = from_rgb(*c);
                    x.c >= 0.05 && apart(x.h, h) < 25.0
                })
                .unwrap_or_else(|| {
                    let l = if light { 0.5 } else { 0.75 };
                    to_rgb(Lch { l, c: 0.12, h })
                })
        });
    let bright = |c| {
        let mut x = from_rgb(c);
        x.l = if light {
            (x.l - 0.08).max(0.2)
        } else {
            (x.l + 0.08).min(0.96)
        };
        readable(x, bg, 4.5)
    };
    let named = [red, green, yellow, blue, magenta, cyan];
    let mut all = [raised; 16];
    for (i, c) in named.into_iter().enumerate() {
        all[i + 1] = legible(c, bg);
        all[i + 9] = bright(c);
    }
    all[7] = fade(0.15);
    all[8] = fade(0.45);
    all[15] = legible(text, bg);
    all
}

struct Group {
    share: f32,
    color: Lch,
}

/// Groups the visibly colored pixels by hue. Near-grey pixels do not vote.
fn groups(image: &DynamicImage) -> Vec<Group> {
    let small = image.thumbnail(128, 128).to_rgba8();
    let mut bins: Vec<Vec<Lch>> = vec![vec![]; BINS];
    let mut total = 0usize;
    for p in small.pixels().filter(|p| p[3] >= 128) {
        total += 1;
        let x = from_rgb([p[0], p[1], p[2]]);
        if x.c >= 0.025 && x.l >= 0.12 {
            bins[(x.h / STEP) as usize % BINS].push(x);
        }
    }
    bins.into_iter()
        .filter(|b| !b.is_empty() && b.len() * 250 >= total)
        .map(|mut b| {
            let share = b.len() as f32 / total as f32;
            // The most vivid quarter speaks for the group.
            b.sort_by(|a, b| b.c.total_cmp(&a.c));
            b.truncate(b.len().div_ceil(4));
            let n = b.len() as f32;
            let (mut x, mut y, mut l, mut c) = (0.0, 0.0, 0.0, 0.0);
            for p in &b {
                let (s, k) = p.h.to_radians().sin_cos();
                x += k;
                y += s;
                l += p.l / n;
                c += p.c / n;
            }
            Group {
                share,
                color: Lch {
                    l,
                    c,
                    h: y.atan2(x).to_degrees().rem_euclid(360.0),
                },
            }
        })
        .collect()
}

/// Background, raised surface, text, accent, second accent.
pub fn palette(image: &DynamicImage) -> [String; 5] {
    let groups = groups(image);
    let score = |g: &Group, from: f32| {
        g.share.sqrt() * g.color.c.powf(1.5) * (1.0 + apart(g.color.h, from) / 60.0)
    };
    let best = |from: f32, keep: &dyn Fn(&Group) -> bool| {
        groups
            .iter()
            .filter(|g| keep(g))
            .max_by(|a, b| score(a, from).total_cmp(&score(b, from)))
            .map(|g| g.color)
    };
    let base = groups.iter().max_by(|a, b| a.share.total_cmp(&b.share));
    let (hue, tint) = base.map_or((0.0, 0.0), |g| (g.color.h, g.color.c));
    let bg = to_rgb(Lch {
        l: 0.2,
        c: (tint * 0.5).min(0.06),
        h: hue,
    });
    let raised = to_rgb(Lch {
        l: 0.33,
        c: (tint * 0.65).min(0.075),
        h: hue,
    });
    let text = readable(
        Lch {
            l: 0.95,
            c: (tint * 0.1).min(0.012),
            h: hue,
        },
        bg,
        7.0,
    );
    let vivid = |x: Lch| Lch {
        l: x.l.clamp(0.76, 0.88),
        c: (x.c * 1.1).clamp(0.09, 0.17),
        h: x.h,
    };
    let (accent, second) = match best(hue, &|_| true) {
        None => {
            let grey = |l| Lch { l, c: 0.0, h: 0.0 };
            (grey(0.88), grey(0.68))
        }
        Some(a) => {
            let b = best(a.h, &|g| apart(g.color.h, a.h) >= 40.0).unwrap_or(Lch {
                h: (a.h + 50.0) % 360.0,
                c: a.c * 0.7,
                l: a.l,
            });
            (vivid(a), vivid(b))
        }
    };
    [
        bg,
        raised,
        text,
        readable(accent, bg, 4.5),
        readable(second, bg, 4.5),
    ]
    .map(|[r, g, b]| format!("#{r:02x}{g:02x}{b:02x}"))
}

#[cfg(test)]
mod tests {
    use super::*;
    use image::{Rgb, RgbImage};

    fn split(a: [u8; 3], b: [u8; 3], part: u32) -> DynamicImage {
        RgbImage::from_fn(100, 100, |x, _| Rgb(if x < part { b } else { a })).into()
    }
    fn rgb(hex: &str) -> [u8; 3] {
        super::rgb(hex).unwrap()
    }

    #[test]
    fn readable_on_any_image() {
        for (a, b) in [
            ([0, 0, 0], [0, 0, 0]),
            ([255, 255, 255], [250, 250, 250]),
            ([10, 20, 200], [0, 0, 60]),
            ([200, 20, 20], [90, 0, 0]),
            ([10, 140, 100], [240, 200, 160]),
            ([255, 255, 0], [255, 0, 255]),
        ] {
            let image = split(a, b, 30);
            let p = palette(&image);
            assert_eq!(p, palette(&image));
            let [bg, _, text, accent, second] = p.each_ref().map(|c| rgb(c));
            assert!(contrast(text, bg) >= 7.0, "{p:?}");
            assert!(contrast(accent, bg) >= 4.5, "{p:?}");
            assert!(contrast(second, bg) >= 4.5, "{p:?}");
        }
    }

    #[test]
    fn terminal_colors_are_readable_and_keep_their_names() {
        let themes = concat!(env!("CARGO_MANIFEST_DIR"), "/themes");
        let mut palettes: Vec<_> = std::fs::read_dir(themes)
            .unwrap()
            .map(Result::unwrap)
            .filter(|entry| entry.path().is_dir())
            .map(|entry| {
                let key = entry.file_name().into_string().unwrap();
                let t = crate::model::stock(&key).unwrap();
                (
                    key,
                    [0, 1, 2, 3, 4].map(|i| rgb(t["palette"][i].as_str().unwrap())),
                )
            })
            .collect();
        assert!(palettes.len() >= 7);
        palettes.push((
            "grey".into(),
            [[119; 3], [130; 3], [255; 3], [120; 3], [90; 3]],
        ));
        palettes.push(("one color".into(), [[0, 0, 255]; 5]));
        for (key, p) in palettes {
            let all = terminal(p);
            for (i, c) in all.iter().enumerate().skip(1) {
                assert!(contrast(*c, p[0]) >= 4.5, "{key} {i}: {c:?}");
            }
            if p[0] == p[1] || key == "grey" {
                continue;
            }
            for (i, h) in [25.0, 145.0, 95.0, 255.0, 325.0, 200.0]
                .into_iter()
                .enumerate()
            {
                let x = from_rgb(all[i + 1]);
                assert!(
                    x.c > 0.04 && apart(x.h, h) < 27.0,
                    "{key} {}: {}",
                    i + 1,
                    x.h
                );
                assert_ne!(all[i + 1], all[i + 9], "{key} {i}");
                // Status lines print black on a color.
                assert!(
                    contrast(all[0], all[i + 1]) >= 3.0,
                    "{key} black on {}",
                    i + 1
                );
            }
        }
    }

    #[test]
    fn grey_and_transparent_stay_neutral() {
        let clear = DynamicImage::new_rgba8(20, 20);
        for image in [split([20; 3], [190; 3], 40), clear] {
            for color in palette(&image) {
                let [r, g, b] = rgb(&color);
                assert!(r.abs_diff(g) <= 1 && g.abs_diff(b) <= 1, "{color}");
            }
        }
    }

    #[test]
    fn small_vivid_area_becomes_accent() {
        let accent = from_rgb(rgb(&palette(&split([40, 66, 80], [255, 150, 40], 5))[3]));
        assert!(apart(accent.h, 60.0) < 25.0, "{}", accent.h);
    }

    #[test]
    fn lake_accent_is_the_moon() {
        let path = concat!(env!("CARGO_MANIFEST_DIR"), "/themes/stillwater/lake.png");
        let p = palette(&image::open(path).unwrap());
        let accent = from_rgb(rgb(&p[3]));
        let bg = from_rgb(rgb(&p[0]));
        assert!((40.0..100.0).contains(&accent.h), "{p:?}");
        assert!((180.0..280.0).contains(&bg.h), "{p:?}");
    }
}
