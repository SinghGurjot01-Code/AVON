# std.memory

Pure-AVON memory management facilities (`v0.6.0`):

- **`Arena`**: 8-byte aligned bump allocator (`Arena::new`, `alloc_bytes`, `alloc_i64`, `alloc_str`, `used`, `capacity`, `remaining`, `reset`, `destroy`).
- **`Rc<T>`**: Generic reference-counted smart pointer (`Rc::<T>::new`, `clone`, `strong_count`, `as_ptr`, `get`, `release`).
