# Çalışma kuralları

Bu depoda çalışan her oturum için geçerlidir. Ayrıntılar: `README.md`.

**main'e birleştirmeden, CI/TestFlight/simülatör iş akışı başlatmadan veya uygulamayı yayınlamadan önce `yayin-ve-ci` skill'ini kullan** (`.claude/skills/yayin-ve-ci/SKILL.md`). Özeti:

- `main`'e alırken başkalarının eklemelerini ezme: önce güncel `main`'i dala birleştir, çakışmaları iki tarafı koruyarak çöz, PR'ı merge commit ile birleştir.
- GitHub Actions'ı tasarruflu kullan: macOS dakikası 10 kat sayılır. CI yalnızca Linux testleri; ayrı macOS derleme işi ekleme veya başlatma.
- İş bitip `main`'e alındığında uygulamayı bir kez, doğrudan TestFlight'a gönder ve sonucu bildir.
