# Changelog

## [1.5.0](https://github.com/ganchdev/quez/compare/v1.4.0...v1.5.0) (2026-12-21)


### Features

* time-weighted scoring v2 for new games ([#126](https://github.com/ganchdev/quez/issues/126)) ([c42a6aa](https://github.com/ganchdev/quez/commit/c42a6aaef0dd33be136f6ad9de21dccac6762293))

## [1.4.0](https://github.com/ganchdev/quez/compare/v1.3.0...v1.4.0) (2026-12-19)


### Features

* add Helm chart for k3s deployment ([#124](https://github.com/ganchdev/quez/issues/124)) ([8bbdc56](https://github.com/ganchdev/quez/commit/8bbdc5665689d3f121ae78729225dd9f31d80ef8))

## [1.3.0](https://github.com/ganchdev/quez/compare/v1.2.0...v1.3.0) (2026-12-18)


### Features

* upgrade to Ruby 3.4 and Rails 8.1; fix gameplay scoring, race and authorization bugs ([#123](https://github.com/ganchdev/quez/issues/123)) ([bc227f2](https://github.com/ganchdev/quez/commit/bc227f231b0665c7e5d274cc3ab223f2f9d7338c))


### Bug Fixes

* avoid signed_id error on question form re-render ([536070b](https://github.com/ganchdev/quez/commit/536070ba6635777c4efa84a7056f54824fa1e82a))
* bump image_processing to 2.3 for critical advisories ([#122](https://github.com/ganchdev/quez/issues/122)) ([d81ef5a](https://github.com/ganchdev/quez/commit/d81ef5a7b72ee6f5fc74af3bcab6e81873ede2cc))
* game player reference ([bff3a39](https://github.com/ganchdev/quez/commit/bff3a391c25aa8d408ba2b915cc89ab9dec003ba))

## [1.2.0](https://github.com/ganchdev/quez/compare/v1.1.0...v1.2.0) (2025-12-01)


### Features

* a few gameplay updates ([#108](https://github.com/ganchdev/quez/issues/108)) ([377ccdc](https://github.com/ganchdev/quez/commit/377ccdccba42fc23fc96881ced25d947dcfaa11d))
* allow answer choice to change before question complete ([377ccdc](https://github.com/ganchdev/quez/commit/377ccdccba42fc23fc96881ced25d947dcfaa11d))
* display time taken on scoreboard ([377ccdc](https://github.com/ganchdev/quez/commit/377ccdccba42fc23fc96881ced25d947dcfaa11d))
* reduce countdown when all players have answered ([377ccdc](https://github.com/ganchdev/quez/commit/377ccdccba42fc23fc96881ced25d947dcfaa11d))
* reduce the default question duration to 20 seconds ([377ccdc](https://github.com/ganchdev/quez/commit/377ccdccba42fc23fc96881ced25d947dcfaa11d))


### Bug Fixes

* failing CI ([#109](https://github.com/ganchdev/quez/issues/109)) ([3fdf13d](https://github.com/ganchdev/quez/commit/3fdf13dc823a0f49009d5e6e19c0b30b80c5551e))

## [1.1.0](https://github.com/ganchdev/quez/compare/v1.0.0...v1.1.0) (2025-04-30)


### Features

* add bonuses to the points system ([#104](https://github.com/ganchdev/quez/issues/104)) ([bc05859](https://github.com/ganchdev/quez/commit/bc0585922f32d906f9afdad0f9a1ca5ed0c81691))


### Bug Fixes

* scoreboard styling, quiz play errors ([52295e9](https://github.com/ganchdev/quez/commit/52295e95c7c7312d43312bcd9cb56dc9e39e0471))

## 1.0.0 (2024-12-26)


### Features

* add duration to questions ([9aa513f](https://github.com/ganchdev/quez/commit/9aa513fb507b56e45abe5e92b77159cc454c83a7))
* add game and game players ([397ccfa](https://github.com/ganchdev/quez/commit/397ccfad16a63c47621adb715682827721b8952f))
* add game questions ([4207f4f](https://github.com/ganchdev/quez/commit/4207f4f70d37965fbb8765f096c6287bfa566dfa))
* add github oauth ([e572e48](https://github.com/ganchdev/quez/commit/e572e48389a383add926410b50969988ded0eb21))
* add player answers ([8b84d39](https://github.com/ganchdev/quez/commit/8b84d39451bca44f75dd1393c923ba6ec2ae8c46))
* add show game question job ([4324d9e](https://github.com/ganchdev/quez/commit/4324d9e2da1ba725285a642127f21874f82205c8))
* adds answers and more controllers ([a6fa420](https://github.com/ganchdev/quez/commit/a6fa4206c32c56c544069f292e0118c8d294850a))
* adds answers count limit ([0154d85](https://github.com/ganchdev/quez/commit/0154d85d2c2df83343200509a59b3705dc9cb10d))
* adds image processing ([f835bc5](https://github.com/ganchdev/quez/commit/f835bc5c67222085275703626b74ff51d0a514a1))
* adds more models ([81d51f0](https://github.com/ganchdev/quez/commit/81d51f0dbe23ef39e74ecfeaa1d8452daaf091fb))
* adds positions ([ee25b73](https://github.com/ganchdev/quez/commit/ee25b73cb8338eaa46f9f8c4c77951308afc7f0d))
* adds quizzes ([c7a2967](https://github.com/ganchdev/quez/commit/c7a2967784283c9f7d24b73b2b78e2420ac64ba8))
* adds solid cable ([e6f2bdd](https://github.com/ganchdev/quez/commit/e6f2bdd0455bd2084afccb36896fa551e1981e04))
* adds solid queue ([ae61c70](https://github.com/ganchdev/quez/commit/ae61c70bf3e1eab77538d906d6100e65a412f268))
* adds some controllers ([10f2c62](https://github.com/ganchdev/quez/commit/10f2c627b050af919ed08a18bb2a34146859eeaa))
* adds ui ([b487bd9](https://github.com/ganchdev/quez/commit/b487bd941aa0bf53a78d7324ccbb33eb540be544))
* adds user status component ([a795378](https://github.com/ganchdev/quez/commit/a795378b2e43c267b887710a8096bd4f7d3b0da3))
* change turbo to morphing ([8cd9d46](https://github.com/ganchdev/quez/commit/8cd9d46e70596c630fb97f0277084ddc26e246ea))
* replace authie with rails 8 auth ([cd76928](https://github.com/ganchdev/quez/commit/cd76928379930c67a3fe4774f19e8badd6b89665))


### Bug Fixes

* end game scoreboard styling ([5a1ae9f](https://github.com/ganchdev/quez/commit/5a1ae9f2e3e250cf2a977447b05ac52403b3122c))
