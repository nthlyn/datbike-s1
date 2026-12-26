# Phần lấy của người khác

Mỗi phần giữ giấy phép riêng của nó. Repo này không chứa file giọng đọc, thư viện đóng gói hay nền bản đồ, các thứ đó tải về lúc build hoặc lúc dùng.

## Có trong mã của repo

| Phần | Nguồn | Giấy phép |
|---|---|---|
| `App/Voice/VoiceModel.swift`: các bước tạo tiếng | [Supertonic](https://github.com/supertone-inc/supertonic), mã mẫu Swift, © Supertone Inc. | MIT |
| `App/Voice/VoiceModel.swift`: xử lý đuôi câu (`cleaned`) | [KorvaTTS](https://github.com/dogenthq/KorvaTTS), `audio_post.py` | Apache 2.0 |
| `App/Resources/kieu_ban_do.json`: kiểu bản đồ, đã tô lại màu và bỏ bớt lớp | Kiểu Dark của [OpenFreeMap](https://github.com/hyperknot/openfreemap-styles) (MIT, Copyright (c) 2023 Zsolt Ero), gốc từ [Dark Matter của OpenMapTiles](https://github.com/openmaptiles/dark-matter-gl-style) | MIT, và giấy phép ghi trong `LICENSE.md` của Dark Matter |

## Tải về lúc build hoặc lúc dùng

| Phần | Nguồn | Giấy phép |
|---|---|---|
| Bản đồ | [MapLibre Native](https://github.com/maplibre/maplibre-native), Copyright (c) 2021 MapLibre contributors, 2018-2021 MapTiler.com, 2014-2020 Mapbox | BSD 2-Clause |
| Chạy mô hình giọng | [ONNX Runtime](https://github.com/microsoft/onnxruntime), Copyright (c) Microsoft Corporation | MIT |
| Giọng Quỳnh Như | [KorvaTTS](https://huggingface.co/dogenthq/KorvaTTS) | Apache 2.0 |
| Dữ liệu và nền bản đồ | [OpenFreeMap](https://openfreemap.org) © [OpenMapTiles](https://www.openmaptiles.org/), dữ liệu từ [OpenStreetMap](https://www.openstreetmap.org/copyright) | Phải ghi nguồn, app ghi trong Cài đặt |

## Chỉ tham khảo, không chép mã

- [ntlong25/db-ers](https://github.com/ntlong25/db-ers) (DuBike): mã các mục Bluetooth và cách xếp byte của xe. Repo đó không có giấy phép nên code đọc xe ở đây viết lại từ đầu.

## Giấy phép MIT

Áp dụng cho Supertonic, OpenFreeMap styles và ONNX Runtime, với dòng bản quyền ở các bảng trên.

> Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

Bản đầy đủ của Apache 2.0: https://www.apache.org/licenses/LICENSE-2.0
