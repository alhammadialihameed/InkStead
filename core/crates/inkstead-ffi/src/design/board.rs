// SPDX-License-Identifier: GPL-3.0-or-later
use crate::{
    InkNotebook, InksteadError, Rect,
    ink::{lock, page_id},
};
#[uniffi::export]
impl InkNotebook {
    pub fn export_whiteboard(
        &self,
        page: String,
        area: Option<Rect>,
        background: bool,
        format: String,
    ) -> Result<Vec<u8>, InksteadError> {
        Ok(lock(&self.inner).export_whiteboard(
            &page_id(&page)?,
            area.map(|r| [r.x, r.y, r.width, r.height].map(f64::from)),
            background,
            &format,
        )?)
    }
}
#[test]
fn negative_area() {
    use crate::{InkPoint, PenTool, StrokeStyle};
    let (_dir, lib) = super::library();
    let item = lib.create_whiteboard("".into(), "Board".into()).unwrap();
    let book = lib.open_notebook(item.notebook_id.unwrap()).unwrap();
    let id = book.pages()[0].id.clone();
    let page = book.open_page(id.clone()).unwrap();
    let point = |x, t_ms| InkPoint {
        x,
        y: -10.,
        pressure: 0.5,
        altitude: 1.,
        azimuth: 0.,
        t_ms,
    };
    page.add_stroke(
        StrokeStyle {
            tool: PenTool::Ballpoint,
            color: "#112233".into(),
            width: 3.,
        },
        vec![point(-19., 0), point(-2., 10)],
    )
    .unwrap();
    let area = Rect {
        x: -20.,
        y: -20.,
        width: 20.,
        height: 20.,
    };
    let export = |r, b, f: &str| book.export_whiteboard(id.clone(), r, b, f.into()).unwrap();
    let ink = export(Some(area.clone()), false, "png");
    assert_eq!(&ink[16..24], &[0, 0, 0, 20, 0, 0, 0, 20]);
    assert_ne!(
        ink,
        export(
            Some(Rect {
                x: 0.,
                y: 0.,
                ..area.clone()
            }),
            false,
            "png"
        )
    );
    assert_ne!(ink, export(Some(area.clone()), true, "png"));
    assert!(export(None, false, "pdf").starts_with(b"%PDF"));
    assert!(String::from_utf8_lossy(&export(Some(area), true, "pdf")).contains("0 0 20 20"));
}
