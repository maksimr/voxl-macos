use std::io::BufRead;

fn main() {
    // The app owns the only writer. A crash or force quit must also stop sharing.
    std::thread::spawn(|| {
        for line in std::io::stdin().lock().lines().map_while(Result::ok) {
            if let Ok(id) = line.parse() {
                voxl::disconnect_client(id);
            }
        }
        std::process::exit(0);
    });
    voxl::run(std::env::args().skip(1));
}
