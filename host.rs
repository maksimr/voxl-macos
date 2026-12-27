use std::io::Read;

fn main() {
    // The app owns the only writer. A crash or force quit must also stop sharing.
    std::thread::spawn(|| {
        let _ = std::io::stdin().read_exact(&mut [0]);
        std::process::exit(0);
    });
    voxl::run(std::env::args().skip(1));
}
