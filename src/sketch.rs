// Maps for the wallpaper change that draws the new picture: where its outlines are, when
// each one is drawn and when each part gets its color. The shell reveals the picture with them.
use anyhow::Result;
use image::{DynamicImage, GrayAlphaImage, LumaA};
use std::{
    cmp::Reverse,
    collections::{BinaryHeap, VecDeque},
    path::Path,
};

// How bright a picture is, so the next change can pick ink that shows on it.
pub fn tone(image: &DynamicImage) -> f32 {
    let small = image.thumbnail(32, 32).to_luma8();
    small.pixels().map(|p| p.0[0] as f32).sum::<f32>() / (255.0 * small.len().max(1) as f32)
}

fn hash(x: u32, y: u32) -> f32 {
    let mut n = x
        .wrapping_mul(374_761_393)
        .wrapping_add(y.wrapping_mul(668_265_263));
    n = (n ^ (n >> 13)).wrapping_mul(1_274_126_177);
    ((n ^ (n >> 16)) & 0xffff) as f32 / 65535.0
}

// Smooth noise from 0 to 1 that changes about once per unit.
fn noise(x: f32, y: f32) -> f32 {
    let (fx, fy) = (x - x.floor(), y - y.floor());
    let (ux, uy) = (fx * fx * (3.0 - 2.0 * fx), fy * fy * (3.0 - 2.0 * fy));
    let at = |dx: u32, dy: u32| hash(x.floor() as u32 + dx, y.floor() as u32 + dy);
    let (top, bottom) = (
        at(0, 0) + (at(1, 0) - at(0, 0)) * ux,
        at(0, 1) + (at(1, 1) - at(0, 1)) * ux,
    );
    top + (bottom - top) * uy
}

// A light blur, so texture and grain do not count as outlines.
fn soften(v: &[f32], w: usize, h: usize) -> Vec<f32> {
    let mut across = vec![0.0; v.len()];
    for y in 0..h {
        for x in 0..w {
            let row = y * w;
            across[row + x] =
                (v[row + x.saturating_sub(1)] + 2.0 * v[row + x] + v[row + (x + 1).min(w - 1)])
                    / 4.0;
        }
    }
    let mut out = vec![0.0; v.len()];
    for y in 0..h {
        for x in 0..w {
            out[y * w + x] = (across[y.saturating_sub(1) * w + x]
                + 2.0 * across[y * w + x]
                + across[(y + 1).min(h - 1) * w + x])
                / 4.0;
        }
    }
    out
}

// Writes lines.png, drawn.png and filled.png into dir. False when the picture has no outlines.
pub fn maps(image: &DynamicImage, dir: &Path) -> Result<bool> {
    let small = image.thumbnail(1280, 1280).to_rgb8();
    let (w, h) = (small.width() as usize, small.height() as usize);
    if w < 64 || h < 64 {
        return Ok(false);
    }
    let mut light: Vec<f32> = small
        .pixels()
        .map(|p| (0.299 * p.0[0] as f32 + 0.587 * p.0[1] as f32 + 0.114 * p.0[2] as f32) / 255.0)
        .collect();
    for _ in 0..BLUR {
        light = soften(&light, w, h);
    }

    // Outlines are the strongest edges, thinned to one pixel across.
    let mut slope = vec![(0f32, 0f32); w * h];
    let mut steep = vec![0f32; w * h];
    for y in 1..h - 1 {
        for x in 1..w - 1 {
            let at = |dx: usize, dy: usize| light[(y + dy - 1) * w + x + dx - 1];
            let gx = at(2, 0) + 2.0 * at(2, 1) + at(2, 2) - at(0, 0) - 2.0 * at(0, 1) - at(0, 2);
            let gy = at(0, 2) + 2.0 * at(1, 2) + at(2, 2) - at(0, 0) - 2.0 * at(1, 0) - at(2, 0);
            slope[y * w + x] = (gx, gy);
            steep[y * w + x] = gx.hypot(gy);
        }
    }
    let mut ridge = Vec::new();
    for y in 1..h - 1 {
        for x in 1..w - 1 {
            let i = y * w + x;
            let (gx, gy) = slope[i];
            if steep[i] < FAINT {
                continue;
            }
            let step = if gx.abs() > 2.414 * gy.abs() {
                1
            } else if gy.abs() > 2.414 * gx.abs() {
                w
            } else if gx * gy > 0.0 {
                w + 1
            } else {
                w - 1
            };
            if steep[i] >= steep[i + step] && steep[i] > steep[i - step] {
                ridge.push((steep[i], i));
            }
        }
    }
    ridge.sort_by(|a, b| b.0.total_cmp(&a.0));
    // The strongest edges start an outline. Weaker ones only carry one on.
    let sure = LENGTH * (w + h);
    let mut line = vec![0u8; w * h];
    for (n, &(_, i)) in ridge.iter().take(3 * sure).enumerate() {
        line[i] = if n < sure { 2 } else { 1 };
    }

    // A stroke is one connected outline. It is drawn along its length from its top.
    let mut seen = vec![false; w * h];
    let mut strokes: Vec<Vec<(usize, u32)>> = Vec::new();
    for start in 0..w * h {
        if line[start] == 0 || seen[start] {
            continue;
        }
        let mut strong = line[start] == 2;
        let mut stroke = vec![(start, 0)];
        let mut queue = VecDeque::from([(start, 0u32)]);
        seen[start] = true;
        while let Some((i, far)) = queue.pop_front() {
            let (x, y) = ((i % w) as i32, (i / w) as i32);
            for (dx, dy) in AROUND {
                let (nx, ny) = (x + dx, y + dy);
                if nx < 0 || ny < 0 || nx >= w as i32 || ny >= h as i32 {
                    continue;
                }
                let n = ny as usize * w + nx as usize;
                if line[n] > 0 && !seen[n] {
                    strong |= line[n] == 2;
                    seen[n] = true;
                    stroke.push((n, far + 1));
                    queue.push_back((n, far + 1));
                }
            }
        }
        if strong && stroke.len() >= SPECK {
            strokes.push(stroke);
        }
    }
    if strokes.is_empty() {
        return Ok(false);
    }
    let longest = strokes
        .iter()
        .flatten()
        .map(|p| p.1)
        .max()
        .unwrap_or(1)
        .max(1) as f32;
    let mut when = vec![f32::NAN; w * h];
    for (n, stroke) in strokes.iter().enumerate() {
        let wait = 0.3 * hash(n as u32, 7);
        for &(i, far) in stroke {
            when[i] = wait + 0.7 * (far as f32 / longest).powf(0.6);
        }
    }

    // Color spreads out from the strokes. It moves fast inside one flat area and slowly
    // across a change of color, so the picture fills shape by shape. Noise makes the front uneven.
    let (fw, fh) = (w / 2, h / 2);
    let cells = fw * fh;
    // Blurred, so a star or a speck of foam does not hold the color back.
    let tint = [0, 1, 2].map(|k| {
        let mut v: Vec<f32> = (0..cells)
            .map(|c| small.get_pixel((c % fw * 2) as u32, (c / fw * 2) as u32).0[k] as f32 / 255.0)
            .collect();
        for _ in 0..BLUR {
            v = soften(&v, fw, fh);
        }
        v
    });
    let grain = fh as f32 / 6.0;
    let rough: Vec<f32> = (0..cells)
        .map(|c| {
            let (x, y) = ((c % fw) as f32 / grain, (c / fw) as f32 / grain);
            0.4 + 1.6 * (0.65 * noise(x, y) + 0.35 * noise(x * 3.0 + 40.0, y * 3.0))
        })
        .collect();
    let mut far = vec![u32::MAX; cells];
    let mut drawn = vec![1f32; cells];
    let mut heap = BinaryHeap::new();
    for &(i, _) in strokes.iter().flatten() {
        let c = (i / w / 2).min(fh - 1) * fw + (i % w / 2).min(fw - 1);
        drawn[c] = drawn[c].min(when[i]);
        if far[c] != 0 {
            far[c] = 0;
            heap.push((Reverse(0u32), c));
        }
    }
    while let Some((Reverse(d), c)) = heap.pop() {
        if d > far[c] {
            continue;
        }
        let (x, y) = ((c % fw) as i32, (c / fw) as i32);
        for (dx, dy) in AROUND {
            let (nx, ny) = (x + dx, y + dy);
            if nx < 0 || ny < 0 || nx >= fw as i32 || ny >= fh as i32 {
                continue;
            }
            let n = ny as usize * fw + nx as usize;
            let jump = tint.iter().map(|v| (v[c] - v[n]).abs()).sum::<f32>() / 3.0;
            let reach = if dx != 0 && dy != 0 { 1.414 } else { 1.0 };
            let next = d + (64.0 * reach * (1.0 + EDGE * jump) * rough[n]) as u32;
            if next < far[n] {
                far[n] = next;
                drawn[n] = drawn[c];
                heap.push((Reverse(next), n));
            }
        }
    }
    // Ranked, so the colored area grows at an even pace whatever the picture.
    let mut rank: Vec<usize> = (0..cells).collect();
    rank.sort_unstable_by_key(|&c| far[c]);
    let mut order = vec![0f32; cells];
    let mut first = 0;
    for n in 0..cells {
        if n > 0 && far[rank[n]] != far[rank[n - 1]] {
            first = n;
        }
        order[rank[n]] = first as f32 / cells as f32;
    }

    // The shell's masks read alpha: the higher it is, the earlier that spot shows.
    // Nothing reaches 1, so a mask at its start shows nothing.
    let field = |early: &dyn Fn(usize) -> f32| {
        GrayAlphaImage::from_fn(fw as u32, fh as u32, |x, y| {
            let v = early(y as usize * fw + x as usize);
            LumaA([255, (255.0 * v).round() as u8])
        })
    };
    GrayAlphaImage::from_fn(w as u32, h as u32, |x, y| {
        let on = !when[y as usize * w + x as usize].is_nan();
        LumaA([255, if on { 255 } else { 0 }])
    })
    .save(dir.join("lines.png"))?;
    field(&|c| 0.98 - 0.88 * drawn[c].min(1.0)).save(dir.join("drawn.png"))?;
    field(&|c| 0.98 - 0.94 * order[c]).save(dir.join("filled.png"))?;
    Ok(true)
}

const AROUND: [(i32, i32); 8] = [
    (-1, -1),
    (0, -1),
    (1, -1),
    (-1, 0),
    (1, 0),
    (-1, 1),
    (0, 1),
    (1, 1),
];
// Blur passes before looking for edges.
const BLUR: usize = 6;
// Edges weaker than this are never outlines.
const FAINT: f32 = 0.08;
// Outline pixels that may start a stroke, as a multiple of the picture's width plus height.
const LENGTH: usize = 4;
// Strokes shorter than this many pixels are dropped.
const SPECK: usize = 64;
// How much a change of color slows the spread of color.
const EDGE: f32 = 30.0;

#[cfg(test)]
mod tests {
    use super::*;
    use image::{Rgb, RgbImage};

    fn picture(paint: impl Fn(f32) -> [u8; 3]) -> DynamicImage {
        RgbImage::from_fn(1280, 720, |x, y| {
            Rgb(paint((x as f32 - 640.0).hypot(y as f32 - 360.0)))
        })
        .into()
    }

    #[test]
    fn color_spreads_from_the_outline() {
        let dir = tempfile::tempdir().unwrap();
        let disc = picture(|r| {
            if r < 180.0 {
                [220, 60, 40]
            } else {
                [20, 30, 60]
            }
        });
        assert!(maps(&disc, dir.path()).unwrap());
        let open = |name| image::open(dir.path().join(name)).unwrap().to_luma_alpha8();
        let (lines, filled) = (open("lines.png"), open("filled.png"));
        let drawn: Vec<f32> = lines
            .enumerate_pixels()
            .filter(|p| p.2.0[1] > 0)
            .map(|(x, y, _)| (x as f32 - 640.0).hypot(y as f32 - 360.0))
            .collect();
        assert!(drawn.len() > 300);
        assert!(drawn.iter().all(|r| (r - 180.0).abs() < 6.0));
        // Half the size: the edge of the disc is at x = 410, the corner is farthest away.
        assert!(filled.get_pixel(410, 180).0[1] > filled.get_pixel(2, 2).0[1]);
        // Every spot is above zero, so the finished picture has no holes.
        assert!(filled.pixels().all(|p| p.0[1] > 0));
    }

    #[test]
    fn flat_and_narrow_pictures_have_no_maps() {
        let dir = tempfile::tempdir().unwrap();
        assert!(!maps(&picture(|_| [40, 40, 40]), dir.path()).unwrap());
        assert!(!maps(&RgbImage::new(1280, 20).into(), dir.path()).unwrap());
        assert!(!dir.path().join("lines.png").exists());
    }
}
