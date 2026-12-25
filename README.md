# Kanji-Uchiwake

![alt text](https://github.com/uchiwakekanji/jp/blob/main/html/local-resources/images/capture-app.png?raw=true)

This Javascript app displays a kanji character's "breakdown view" -- all components subdivided -- with associations to related kanji sharing those components.

The JSON file is adapted from kanjidic2.xml, available from http://www.edrdg.org/wiki/index.php/KANJIDIC_Project (Old Page : http://www.edrdg.org/kanjidic/kanjd2index.html).

Try this apps : https://uchiwakekanji.github.io/jp/

## Install and offline use

Uchiwake Kanji can be installed as a web app from the browser menu. On iPhone or iPad, open the site in Safari, choose **Share**, then **Add to Home Screen**. On supported desktop and Android browsers, use the browser's **Install app** option.

The app caches its static interface and kanji data after the first successful online visit. Once the cache is ready, the map and bundled lookup data remain available offline. External dictionary links still need an internet connection. The app is served over HTTPS on GitHub Pages; service workers also work on `localhost` for local development.

When publishing an update that changes cached files, increment `CACHE_NAME` in `sw.js` so installed copies activate the new cache.
