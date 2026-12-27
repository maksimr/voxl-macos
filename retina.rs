//! One process-owned HiDPI display for a Mac with no attached screen.
use super::ffi::*;
use objc2::rc::{Allocated, Retained};
use objc2::runtime::{AnyClass, AnyObject};
use objc2::{msg_send, sel};
use objc2_foundation::{NSArray, NSSize, NSString};
use std::time::{Duration, Instant};

pub(super) struct Display {
    pub id: u32,
    _owner: Retained<AnyObject>,
}

// CoreGraphics displays have no AppKit thread affinity. Only the capture pipeline owns it.
unsafe impl Send for Display {}

const VOXL: u32 = u32::from_be_bytes(*b"VOXL");

// A released display can remain listed until WindowServer wakes.
pub(super) fn is_voxl(id: u32) -> bool {
    unsafe { CGDisplayVendorNumber(id) == VOXL && CGDisplayModelNumber(id) == 1 }
}

pub(super) fn headless(id: u32) -> bool {
    unsafe {
        CGDisplayVendorNumber(id) == u32::from_be_bytes(*b"unkn")
            && CGDisplayModelNumber(id) == u32::from_be_bytes(*b"virt")
    }
}

pub(super) fn create() -> Option<Display> {
    // CGVirtualDisplay is private. Fall back to the system display if unavailable.
    let descriptor = AnyClass::get(c"CGVirtualDisplayDescriptor")?;
    let display = AnyClass::get(c"CGVirtualDisplay")?;
    let mode = AnyClass::get(c"CGVirtualDisplayMode")?;
    let settings = AnyClass::get(c"CGVirtualDisplaySettings")?;
    for setter in [sel!(setName:), sel!(setVendorID:), sel!(setProductID:), sel!(setSerialNum:),
                   sel!(setMaxPixelsWide:), sel!(setMaxPixelsHigh:), sel!(setSizeInMillimeters:)] {
        descriptor.instance_method(setter)?;
    }
    display.instance_method(sel!(displayID))?;
    display.instance_method(sel!(initWithDescriptor:))?;
    display.instance_method(sel!(applySettings:))?;
    mode.instance_method(sel!(initWithWidth:height:refreshRate:))?;
    settings.instance_method(sel!(setHiDPI:))?;
    settings.instance_method(sel!(setModes:))?;
    let screen = objc2::rc::autoreleasepool(|_| unsafe {
        let d: Retained<AnyObject> = msg_send![descriptor, new];
        let _: () = msg_send![&d, setName: &*NSString::from_str("Voxl Retina")];
        let _: () = msg_send![&d, setVendorID: VOXL];
        let _: () = msg_send![&d, setProductID: 1u32];
        let _: () = msg_send![&d, setSerialNum: 1u32];
        let _: () = msg_send![&d, setMaxPixelsWide: 3840u32];
        let _: () = msg_send![&d, setMaxPixelsHigh: 2160u32];
        let _: () = msg_send![&d, setSizeInMillimeters: NSSize::new(443.0, 249.0)];
        let m: Allocated<AnyObject> = msg_send![mode, alloc];
        let m: Option<Retained<AnyObject>> = msg_send![m, initWithWidth: 1920u32, height: 1080u32, refreshRate: 60.0f64];
        let s: Retained<AnyObject> = msg_send![settings, new];
        let _: () = msg_send![&s, setHiDPI: 1u32];
        let _: () = msg_send![&s, setModes: &*NSArray::from_slice(&[&*m?])];
        let v: Allocated<AnyObject> = msg_send![display, alloc];
        let v: Option<Retained<AnyObject>> = msg_send![v, initWithDescriptor: &*d];
        let v = v?;
        let ok: bool = msg_send![&v, applySettings: &*s];
        let id: u32 = msg_send![&v, displayID];
        (ok && id != 0).then_some(Display { id, _owner: v })
    })?;
    // WindowServer publishes the new display and mode asynchronously.
    let start = Instant::now();
    while start.elapsed() < Duration::from_secs(3) {
        if super::active_displays() == [screen.id] && is_voxl(screen.id) {
            let size = unsafe { CGDisplayBounds(screen.id) }.size;
            if (size.width, size.height) == (1920.0, 1080.0)
                && super::native_scale(screen.id) == 2.0
                && (!unsafe { CGPreflightScreenCaptureAccess() }
                    || super::stream::shareable_display(screen.id).is_ok())
            {
                return Some(screen);
            }
        }
        std::thread::sleep(Duration::from_millis(50));
    }
    None
}

#[test]
#[ignore = "temporarily changes the display; run only on an awake, idle headless Mac"]
fn headless_retina() {
    let ids = super::active_displays();
    assert!(ids.len() == 1 && headless(ids[0]));
    {
        let mut s = super::SETTINGS.lock();
        s.display = u32::MAX;
        s.follow_main = true;
        s.max_pixels = 3840.0 * 2160.0;
        s.virtual_retina = true;
    }
    let id = super::capture_display().unwrap();
    assert!(is_voxl(id));
    assert_eq!(super::capture_display().unwrap(), id);
    assert_eq!(super::capture_size(id), (3840, 2160));
    super::SETTINGS.lock().virtual_retina = false;
    super::SETTINGS.lock().retina = None;
    for _ in 0..100 {
        let ids = super::active_displays();
        if ids.len() == 1 && headless(ids[0]) { return; }
        std::thread::sleep(Duration::from_millis(50));
    }
    panic!("macOS did not restore its headless display");
}
