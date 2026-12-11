# Lumen boards

Rendered design boards, for reference only. Serve a folder over HTTP and open a board:

    cd boards/apple && python3 -m http.server 8123
    # open http://127.0.0.1:8123/iPad-Study.dc.html

`support.js` is the board runtime each board loads. Opening a board straight from disk (file://) does not work.
