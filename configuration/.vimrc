" http://vimdoc.sourceforge.net/htmldoc/help.html

"colorscheme industry
set encoding=utf8

set nocompatible
set ruler
set backspace=indent,eol,start whichwrap+=<,>,[,]
set wildmenu                      " При авто-дополнении в командной строке над  ней выводятся возможные варианты 
set wildmode=list:longest,full    " вывести весь список сразу доступных вариантов, а затем перебором 
set tabstop=4                     " для табуляции используется 4 робелов
set expandtab                     " Заменять TAB на пробелы 
set softtabstop=4                 " при вводе табуляции или удалении отступов с помощью клавиши Backspace, будет использоваться 4 пробела для имитации табуляции.
set shiftwidth=4                  " определяет количество пробелов, используемых при изменении уровня отступов с помощью команд >> и <<.
set number                        " включить нумерацию строк
set nocursorline nocursorcolumn   " отключить выделение тек сроки 
set smartindent                   "smartindent (выключена) — делает то же, что и autoindent плюс автоматически выставляет отступы в «нужных» местах. В частности, отступ ставится после строки, которая заканчивается символом {, перед строкой, которая заканчивается символом }, удаляется перед символом #, если он следует первым в строке и т.д. (подробнее help 'smartindent').  
set autoread                      " Включение автоматического перечитывания файла при изменении 
set autowriteall                  " Автоматически сохранять файл при переключении буферов 
set smarttab
set showcmd                 " Включаем отображение выполняемой в данный момент команды в правом нижнем углу экрана
set showmatch               " Показывать первую парную скобку после ввода второй
set showtabline=2           " Показывать строку вкладок всегда
" set laststatus=2          " Показывать строку статуса всегда
" set title                 " Показывать имя буфера в заголовке терминала
" set list                  " Включить подсветку невидимых символов
set nowrap
set textwidth=120
set colorcolumn=120             " визуальная граница ширины строки
highlight ColorColumn ctermbg=darkgray " задаёт цвет фона для столбца, указанного в предыдущей команде. В данном случае фон будет тёмно-серым
set scrolloff=5                 " не прижимать курсор к краю экрана (nowrap + длинные строки C++)
set foldcolumn=3                "колонка шириной в 3 символа, обозначающая где какие фолдинги и какого уровня. По ней можно будет кликать для сворачивания-разворачивания
set foldmethod=syntax  " or indent
set hidden
set linebreak
set undolevels=1000
set undofile           " undo переживает перезапуск
set history=128
set backup
set backupdir=~/tmp/source
set swapfile
set virtualedit=all   
set keymodel=startsel  " Using a shifted special key starts selection
set incsearch          " Показывает соответствие шаблону поиска во время набора шаблона
set hlsearch           " заставляет Vim подсвечивать соответствия последнему шаблону поиск
set ignorecase                    " без учета регистра
set smartcase           " ...но с учётом, если в шаблоне есть заглавные
set mouse=a                       " использование mouse (а - все доступные режимы)
set mousemodel=popup              " режим использования mouse 
set mousehide
set fileencodings=utf-8,cp1251,koi8-r,cp866

set sessionoptions=curdir,buffers,tabpages
set fileformat=unix    " Формат файла по умолчанию
set ffs=unix,dos,mac   " Формат файла, который влияет на окончания строк – будет перебирать в указанном порядке
set bg=light "set background=light  "dark " Задаем фон терминала, что влияет на подсветку light

" enable syntax and plugins 
syntax enable
filetype plugin on                " подгрузка плагинов по типу файла
filetype indent on                " отступы по типу файла

" https://github.com/junegunn/vim-plug
" -----------------------------------------  INSTALL PLUGINS ------------------------------
call plug#begin('~/.vim/plugged')

Plug 'jlanzarotta/bufexplorer'
Plug 'skywind3000/asyncrun.vim'
Plug 'vim-airline/vim-airline' 
Plug 'majutsushi/tagbar'
Plug 'dense-analysis/ale'

call plug#end()
" ----------------------------------------------------------------
"  PlugStatus
"  PlugUpdate
"
"  :source %
"  :PlugInstall [name ...]
"
" -----------------------------------------  end INSTALL PLUGINS ------------------------------ 

colorscheme industry 

" F: ------------------------------------------       F1-12          --------------

" save
nmap <F2> :w!<cr>
vmap <F2> <esc>:w!<cr>i
imap <F2> <esc>:w!<cr>i
imap <S-F2> <esc>:wa!<CR>a
nmap <S-F2> <esc>:wa!<CR>

" buffer explorer
nmap <F5> <esc>:BufExplorer<cr>
vmap <F5> <esc>:BufExplorer<cr>
imap <F5> <esc>:BufExplorer<cr>

" prev buffer
map <F6> :bp<cr>
vmap <F6> <esc>:bp<cr>i
imap <F6> <esc>:bp<cr>i

" next buffer
map <F7> :bn<cr>
vmap <F7> <esc>:bn<cr>i
imap <F7> <esc>:bn<cr>i

" tag explore
nnoremap <F9> :TagbarToggle<CR>

" <F10> <Cmd>call CloseCurBuf()<CR>
map <F10> :bd<cr>
vmap <F10> <esc>:bd<cr>
imap <F10> <esc>:bd<cr>

" вызов проводника для навигации
map <F12> :Ex<cr>
vmap <F12> <esc>:Ex<cr>i
imap <F12> <esc>:Ex<cr>i

" ----------------------------------------------------- end F* ----------------------

" сдвиг выделенного текста
vmap < <gv
vmap > >gv

" найти
nmap <Leader>f :/<c-r>=expand("<cword>")<cr>\>/<cr>
imap <Leader>f <esc>:/\<<c-r>=expand("<cword>")<cr>\>/<cr>

" замена
map  <Leader>r <esc>:%s/\<<c-r>=expand("<cword>")<cr>\>/

map <C-q> <esc>:qa!<cr>
map <Leader><esc> :qa!<cr>

nmap <C-y> dd
imap <C-y> <esc>ddi

imap <C-d> <esc>yypi

map  <C-z> <C-G>u

" PATH: -------------------------------------------------------------
" для комманд gf (и родственные к ней), которая открывает файл, чье имя находится под курсором.
"let &path.="src/include,/usr/include/AL," " Это позволяет Vim находить заголовочные файлы, расположенные в этих директориях

" .                │ текущая директория
" **               │ все подкаталоги от cwd, бесконечная глубина
" **2              │ подкаталоги, но максимум 2 уровня
" /usr/include/**2 │ то же, но от заданного каталога
set path+=**3

" add extra paths from .vim.extpaths.
"       in .bashrc:
"       # add additional search paths to vim.
"VIM_EXTPATHS="$HOME/.vim.extpaths"
"if [ ! -e "$VIM_EXTPATHS" ] || [ "/usr/bin/cpp" -nt "$VIM_EXTPATHS" ]; then
"    echo | cpp -v 2>&1 | \
"    awk '/^#include </ { state=1 } /End of search list/ { state=0 } /^ / && state { print "set path+=" su
"fi.
" include path
" /**2 - означает уровень вложенности, т.е. на будет включать 2 уровня поддиректорий

let s:extpaths=expand("$HOME/.vim.extpaths")
if filereadable(s:extpaths)
    execute "source ".s:extpaths
endif
"echom printf("current  path: %s" , :set path? )

" AUTOCOMPLETE FOR FIND IN PATH: ------------------------------------
" :find (:n, :f) имя 
" - жмем TAB для поиска по части имени
" - Use * to make it fuzzy

" - :b lets you autocomplete any open buffer
" - ls открытые буфера, можно перейти просто нажав номер буф

" TAGS: -------------------------------------------------------------
" ctags Universal Ctags (проверено: 6.2.1, все флаги валидны)
set tags+=$HOME/.vim/tags/curtags
set tags+=$HOME/.vim/tags/systags
set tagrelative
" ':' входит в слово -> <cword> на 'cout' в 'std::cout' даёт 'std::cout',
" <C-]> прыгает на std::cout (iostream), а не на первый попавшийся 'cout' (catch2)
" убрано из-за ломки * и #; для тегов используем g<C-]>
" set iskeyword+=:
set completeopt=menuone,menu,longest,preview

" каталог текущего файла - используется в командах ctags ниже
function! GetPath()
  return expand("%:p:h")
endfunction

" :echo @%                |" directory/name of file
":echo expand('%:t')     |" name of file ('tail')
":echo expand('%:p')     |" full path
":echo expand('%:p:h')   |" directory containing file ('head')

" директории из 'path' (в т.ч. подключенные из ~/.vim.extpaths) для ctags
" глубина рекурсии **N срезается - рекурсию задает -R
function! GetIncludePaths()
  let seen = {}
  let out = []
  for p in split(&path, ',')
    let p = substitute(p, '\*\*\d*', '', '')
    let p = expand(p)
    let p = substitute(p, '/$', '', '')
    if p !=# '.' && isdirectory(p) && !has_key(seen, p)
      let seen[p] = 1
      call add(out, p)
    endif
  endfor
  return join(out, ' ')
endfunction

" --- обновление ctags ----------------------------------------------
" <Leader>t  -> ~/.vim/tags/curtags  текущий проект (дозапись)
" <Leader>T  -> ~/.vim/tags/systags  системные заголовки (перезапись)
" --langmap вместо --languages: последний включает сломанный TOML-парсер Cargo
" и сыплет "Warning: Enabling Cargo subparser..." на stderr при каждом сохранении
" +x  = extern declarations (kind 'x' выключен по умолчанию) - иначе std::cout из
"       `extern ostream cout;` не попадает в теги и <C-]> прыгает в catch2
" -G  = guess language for файлов без расширения (iostream, vector, string в
"       g++-v16/), иначе они не парсятся вовсе
let g:ctags_args = '--fields=+niaS --fields=+K --c++-types=+px --c-types=+px '
           \ . '--c++-kinds=+plcfghstuvx '
           \ . '--extras=+qrp -G '
           \ . '--exclude=./build --exclude=./.git --exclude=./third_party '
           \ . '--exclude=*.py --exclude=*.js --exclude=*.sh --exclude=*.rb '
           \ . '--exclude=*.pl --exclude=*.lua --exclude=*.go --exclude=*.rs '
           \ . '--exclude=*.m4 --exclude=*.cmake --exclude=Makefile '
           \ . '--langmap=C:.c.h,C++:.c++.cc.cpp.cxx.hpp.hh.hxx'

nnoremap <Leader>t <esc> :exec "!ctags -f ~/.vim/tags/curtags -R --append=yes " . g:ctags_args . " " . GetPath() <CR>
" <Leader>T -> фоновая пересборка systags (только пути из 'path' / .vim.extpaths)
nnoremap <Leader>T <esc> :execute "AsyncRun! ctags -f ~/.vim/tags/systags -R --append=no " . g:ctags_args . " " . GetIncludePaths()<CR>
let g:asyncrun_bell = 1 " звонок по завершении

"map <Leader>t <esc> :exec "!ctags -f ~/.vim/tags/curtags -R --fields=+niaS --c++-types=+px --c-types=+px --c++-kinds=+plcfghstuv --extras=+qr --append=no --languages=C,C++" GetPath() <cr>
"map <Leader>T <esc> :exec "!ctags -f ~/.vim/tags/systags -R --fields=+niaS --c++-types=+px --c-types=+px --c++-kinds=+plcfghstuv --extras=+qr --append=yes --languages=C,C++" GetPath() <cr>

" --- точечное обновление тегов одного файла -------------------------
" пересобирает ctags только для текущего файла: его старые записи
" удаляются, новые добавляются, теги остальных файлов не трогаются.
function! UpdateCurrentFileTags()
  let l:f = expand('%:p')
  let l:tagsfile = expand('$HOME/.vim/tags/curtags')
  if !filereadable(l:tagsfile) | return | endif

  let l:tmp = tempname()
  silent! exec "!ctags -f " . shellescape(l:tmp) . " --append=no " . g:ctags_args . " " . shellescape(l:f)

  " выкинуть из файла тегов все записи текущего файла
  let l:lines = readfile(l:tagsfile)
  call filter(l:lines, 'v:val !~# "\t" . fnameescape(l:f) . "\t"')
  " добавить свежие теги
  call extend(l:lines, readfile(l:tmp))
  call writefile(l:lines, l:tagsfile)
  call delete(l:tmp)
endfunction

" обновление тегов по сохранению
"augroup curtags_update
"  autocmd!
"  autocmd BufWritePost *.c,*.h,*.cc,*.cpp,*.cxx,*.hpp,*.hh,*.hxx call UpdateCurrentFileTags()
"augroup END

nnoremap <Leader>tg <esc> :call UpdateCurrentFileTags()<CR>

" COMPLETE: ----------------------------------- complete -----------------------------
" https://vim.fandom.com/wiki/C%2B%2B_code_completion
" check:   :verbose set completefunc    :verbose set omnifunc
"
" auto complete options
" (после "]" обязателен запятой, иначе E535; проверено)
set complete=.,k,b,t,],i,d,w,u


"  AUTOCOMPLETE: по tags -----------------------------
" по ^x откроется выбор возможных дополнений  ^ - Ctrl
" ^X mode (^]^D^E^F^I^K^L^N^O^Ps^U^V^Y)
" 
" например набераем /bin/u +^x^f получаем список возможных дополнений
"	 /bin/udevadm    
"	 /bin/umount    
"	 /bin/uname      
"	 /bin/uncompress
" - ^x^n по текущему файлу
" - ^x^f по имени айла (works with our path trick!)
" - ^x^] по тегам
" - ^n   по всем определенным в 'complete' option

" NOW WE CAN:
" - ^n  ^p передвижение по списку

" FILE BROWSING: -------------------------- Tweaks for browsing

" COMMENTARY: --------------------------------------------------------------------------
" - коментируем блок: выделяем по Ctrl+v первые символы (позиции) блока
" потом I - редактирование (переход на первую позицию)
" набираем символ комента + ESC
" - снимаем комент: по Ctrl+v выделяем комент и удаляем его

" SESSION: -------------------------------------------
set sessionoptions+=options

autocmd VimEnter * call LoadSession()
autocmd VimLeave * call SaveSession()

function! SaveSession()
    if has("win32")
        silent execute 'mksession! C:/vim/sessions/session.vim'
    else
        silent execute 'mksession! $HOME/.vim/session.vim'
    endif
endfunction

function! LoadSession()
    if argc() == 0
        if has("win32")
            silent execute 'source C:/vim/sessions/session.vim'
        else
            silent execute 'source $HOME/.vim/session.vim'
        endif
    endif
endfunction

" VCSCOMMAND: --------------------------------------------------------------------
" :VCSVimDiff    " vimdiff различие между текущим файлом и посл. версией
" :VCSLog        " история текущ файла 
" :VCSCommit     " сохранить текущ изменения
" :VCSAdd        " добавляет файл в SVN !!! не комитит
" :VCSDiff       " тож сравнение
" :VCSInfo       " расширенная инфа по текущ файлу
" :VCSDelete     " удвлить тек файл из svn репозитория

" ALE: ---------------------------------------------------------------------------
let g:ale_linters = {'c': ['clangd'], 'cpp': ['clangd']}
let g:ale_completion_enabled = 1
let g:ale_linters_explicit = 1

"  path for compile_commands.json
let g:ale_cpp_clangd_options = '--compile-commands-dir=/hoome/vmark/MY/dev/BO/from/backofficenew/last_c++17'

nnoremap <leader>qf :ALECodeAction<CR> " для просмотра clangd возможные исправления
" compile_commands.json нужен в корне проекта (bear -- make clean all ) для корректной работы

"---------------------------------------------------------------------------------

" original status line
"set statusline=%<%f%h%m%r\ ascii=%03b\ hex=%02B\ %{&encoding}\ %l,%c%V\ %P\ %{&ff}
"set laststatus=2

" STATUS LINE:  -----------------------------------------------------------------------
let g:airline_extensions = ['branch', 'ale']
let g:airline#extensions#ale#enabled = 1
let airline#extensions#ale#error_symbol = 'E:'
let airline#extensions#ale#warning_symbol = 'W:'

let g:airline#extensions#branch#enabled = 1
" let g:airline#extensions#branch#use_vcscommand = 0            " использовать vcscommand.vim
let g:airline#extensions#branch#displayed_head_limit = 10     " ограничить отображение
let g:airline#extensions#branch#format = 1                    " отображение 'feature/foo' -> 'foo'

let g:airline#extensions#tagbar#enabled = 1
" change how tags are displayed (:help tagbar-statusline) >
  let g:airline#extensions#tagbar#flags = ''  "(default)
  let g:airline#extensions#tagbar#flags = 'f'
  let g:airline#extensions#tagbar#flags = 's'
  let g:airline#extensions#tagbar#flags = 'p'

"let g:airline#extensions#keymap#enabled = 0 "Не показывать текущий маппинг
let g:airline_section_a = airline#section#create(['mode',' ','branch'])
let g:airline_section_b = airline#section#create_left(['%<%F%h%m%r'])
let g:airline_section_c = airline#section#create(['ascii=%03b hex=%02B',' : ','ffenc'])
let g:airline_section_x = airline#section#create(['filetype'])
let g:airline_section_y = airline#section#create(['%P'])
let g:airline_section_z = airline#section#create_right(['%l:%c']) "Кастомная графа положения курсора
" ??? let g:airline_section_error = airline#section#create_rigth(['%l','%c']) "Кастомная графа положения курсора
" ??? let g:airline_section_warning = airline#section#create_rigth(['%l','%c']) "Кастомная графа положения курсора
 

" GUI:  --------------------------- GUI ------------------------------------------
" настройка внешнего вида для GUI
if has('gui')
    " отключаем графические табы (останутся текстовые,
    " занимают меньше места на экране)
    set guioptions-=e
    " отключить показ иконок в окне GUI (файл, сохранить и т.д.)
    set guioptions-=T

    if has('win32')
        set guifont=Lucida_Console:h10:cRUSSIAN::
    else
        set guifont=Terminus\ 10
    endif
endif
 "--------------------------- GUI --------------------------- 

" SNIPETS: ------------------------------------------------------------------------


" JSON: -----------------------------------------



" HELP: ---------------------------------------------!!!! 
"---------------------------- Multiply-cursor ----------------
"  -> заменить old_i На new_i
"  for(long long old_i = 0; old_i < s; ++old_i) {
"        str2.append(std::to_string(old_i));
"        su.emplace(str2);
"  }
"  - по <C-n> выделяем все old_i
"  - затем набираем символ с (коректировка)
"  - набираем новое имя new_i
"  - ESC Для выхода из режима
"
"  
"  -> взять в кавычки и "спрямить"
"  12   
"  2222 
"  2    
"  33333
"  - добавляем пробелы , что бы выровнять правые края
"  - выделяем прямоугольно весь текст
"  - <C-n> и символ i (вставка)
"  - набираем "  и двигаем курсор вправо до конца, там тоже ставим " и , получим
"   "12   ",
"   "2222 ",
"   "2    ",
"   "33333",
"  - выделяем блок и набираем  gJ все спрямляется
"   "12   ", "   "2222 ", "   "2    ", "   "33333", 
"
"  -> обратное действие
"  - выделяем , и потом все , по <C-n>
"  - набираем символ с (коректировка) и жмем Enter
"   "12   "
"   "2222 " 
"   "2    " 
"   "33333" 
"  - получим перенос и выделение на первых строках (кроме первой), курсором
"  поднимем выделение вверх и удалим " , потом передвинем выделение вправо и
"  опять удалим "
"    12   
"    2222 
"    2    
"    33333
" ----------- -------------------- HELP --------------!!!!
"  use help system !!!   comands in  :help i_  insert mode ; :help v_  visual mode;
"  :helpgrep omni
"  then :cn, :cp, :cl


" ДЕЙСТВИЯ НАД ОБЛАСТЬЮ ОБЬЕКТА
"   Дейтсвия            область          обьект
"   с - изменить        i - внутри       w - слово 
"   у - скопировать     a - включая      t - тег
"   d - удалить                          } - абзац
"                                         " - текст в кавычках
"  например:   ci"  заменить весь обект (там где курсор) внутри ковычек (то чем ограничен блок
"  если выделить область и нажать например r* ,то вся область заполнится *

 
" ЗАМЕНИТЬ В ВЫДЕЛЕННОЙ ОБЛАСТИ:
"  просто выделите строки, где вы хотите найти / заменить в одном из визуальных режимов:
"    VISUAL режим (V)
"    VISUAL BLOCK режим (Ctrl+V)
"    VISUAL LINE режим ( Shift+V, работает лучше всего в вашем случае)
"  после того, как вы выбрав строки для замены, введите команду:
"    :s/<search_string>/<replace_string>/g
" Вы заметите, что в диапазоне '<,'> будет вставлен автоматически для вас:
"    :'<,'>s/<search_string>/<replace_string>/g
"  здесь '< означает первая выделенная строка и '> означает последняя выделенная строка.

" ИСТОРИЯ
" q:  история команд

" ДЕЙСТВИЯ НАД ОКНАМИ
" :split                   горизонтальное разбиение
" :vsplit                  вертикальное разбиение
" Ctr+W, затем
"  с                      закрыть окно
"  =                      установить равный размер окон
"  hjkl или стрелочки     перемещение между окнами 
"
" удалить все пробелы длинной больше 2 символов
" :%s/\s\{2,}//g
"
 " Запись и просмотр макроса
" qa  - начать запись в регистр a.
" q   - окончить запись.
" "ap - просмотр записанного
" @a  - повторить записанное



" :%s/,//g     replace , to space in all text
" %s/\r/\r/g   replace ^M to LF

" ============================================================================
" C/C++: НАВИГАЦИЯ ПО CTAGS + ПОИСК ПО INCLUDE-ФАЙЛАМ
" ----------------------------------------------------------------------------
" --- переходы по символам (встроенное, поверх ctags) ---
"   g]           выбрать из списка тегов
"   Ctrl-] / Ctrl-T   переход по тегу и обратно
"
" --- поиск по подключённым файлам ---
"   [i           все определения символа во всех #include
"   ]i            перейти к следующему
"   [I            интерактивный выбор из списка
"   Ctrl-W ]      показать символ во фрейме, не уходя из файла
"   d[            перейти к строке #include под курсором
"   Ctrl-I d      то же после перехода
"   ]d / [d       также показ объявлений
"

" -------------------------------------- LLAMA 
" Vim подхватывает плагин автоматически через пакеты, без строки в ~/.vimrc.
"     Плагин лежит здесь:
"     ~/.vim/pack/llama/start/llama-vim/
"     Каталог start означает: при обычном запуске Vim сам добавляет его в runtimepath и загружает plugin/llama.vim после
"     чтения ~/.vimrc. Поэтому :LlamaStart, <Leader>a* и остальное доступны без настройки.
"     Дальше уже сам plugin/llama.vim читает необязательный конфиг:
"     ~/.config/llama-vim/llama.vim
" Настройки llama.vim (подключается автоматически при старте Vim).
" Секретов здесь нет: доступ к Oracle — в ~/.config/llama-vim/oracle.env
"
" Плагин можно использовать: :LlamaStart 3b, :LlamaIndex, :LlamaInitProject, дальше — <Leader>a* для C++ и <Leader>o* для Oracle.
"
"
"  >>>>>  Коротко:
"     Запускать сервер заранее не обязательно. При g:llama_auto_server = 1 (у вас включено) плагин сам поднимет локальный
"     llama-server при первом запросе. Первый запрос будет ждать загрузку модели.
"     Порядок:
"     :LlamaStart 3b      " можно явно запустить/проверить
"     :LlamaStatus
"     :LlamaIndex         " один раз для проекта
"     :LlamaInitProject   " один раз, затем заполнить .llama/project.md
"     Дальше в C++-файле — <Leader>ae, <Leader>ac и т.д.
"     Если сервер уже работает на 127.0.0.1:8080, плагин просто подключится к нему.
"
" >>>> для изменения модели при запуске:
" llama-server уже запущен с моделью 3b. g:llama_model влияет только на запуск сервера, а не на уже работающий процесс.
"     :LlamaStart 2b при живом сервере тоже не переключит модель — скрипт увидит, что сервер работает, и ничего не сделает.
"     Нужно перезапустить:
"     :LlamaRestart 2b
"     или:
"     :LlamaStop
"     :LlamaStart 2b
"     Проверить:
"     :echo g:llama_model
"     :LlamaStatus
"     Если g:llama_model всё ещё 3b, значит конфиг не перечитан — перезапустите Vim или выполните:
"     :let g:llama_model = '2b'
"     :LlamaRestart
"     После этого статус должен показать Qwen3.5-2B-Q4_K_M.gguf.
"                 Основные маппинги (<Leader> по умолчанию \):
"     │ \ae                                              │ объяснить функцию/выделение                                               │  
"     │ \av                                              │ code review                                                               │  
"     │ \af                                              │ исправить и применить в буфер                                             │  
"     │ \aR                                              │ рефакторинг                                                               │  
"     │ \at                                              │ написать тесты                                                            │  
"     │ \ad                                              │ Doxygen-комментарии                                                       │  
"     │ \ai                                              │ изменить по инструкции                                                    │  
"     │ \aF                                              │ исправить ошибки из quickfix/loclist                                      │  
"     │ \aD                                              │ показать diff последней правки                                            │  
"     │ \aI                                              │ построить индекс проекта                                                  │  
"     │ \as                                              │ символ под курсором                                                       │  
"     │ \au                                              │ вызовы функции (callers)                                                  │  
"     │ \aP                                              │ показать контекст, который уйдёт модели                                   │ 
"     │ \aw                                              │ review файла целиком                                                      │  
"     │ \aU                                              │ список функций файла                                                      │  
"     │ \aV                                              │ review функций пакетом                                                    │  
"     │ \aC                                              │ автодополнение из normal mode                                             │  
"     ├──────────────────────────────────────────────────┼───────────────────────────────────────────────────────────────────────────┤  
"     │ <C-l> в insert                                   │ сгенерировать/принять дополнение                                          │  
"     ├──────────────────────────────────────────────────┼───────────────────────────────────────────────────────────────────────────┤  
"     │ \ac                                              │ чат                                                                       │  
"     │ \aN                                              │ новый чат                                                                 │  
"     │ \am                                              │ меню                                                                      │  
"     │ \aS                                              │ self-test                                                                 │  
"     │ \aT                                              │ статус сервера                                                            │  
"     │ \aK                                              │ остановить сервер                                                         │  
"     └──────────────────────────────────────────────────┴───────────────────────────────────────────────────────────────────────────┘  
"     В normal mode \ae, \av, \af, \aR, \at, \ad, \ai работают с функцией под курсором, в visual — ровно с выделением.                  
"     После \af правка применяется in-place, отменяется через u, diff — \aD.
"     Отдельной маппинг-клавиши для :LlamaOptimize нет — только команда.
"
" >>>>>         Основные маппинги Oracle (<Leader> по умолчанию \):
"     ┌───────────────────────────────────────────┬──────────────────────────────────────────────────────────────────────────────────┐  
"     │ \oq                                       │ вопрос к Oracle → SQL                                                            │  
"     │ \os                                       │ построить/обновить кэш схемы                                                     │  
"     │ \oS                                       │ перечитать oracle.env и обновить схему                                           │  
"     │ \or                                       │ выполнить SQL read-only                                                          │  
"     │ \oR                                       │ выполнить изменение (только при ALLOW_WRITE=1)                                   │  
"     │ \oe                                       │ EXPLAIN PLAN для SQL                                                             │  
"     │ \od                                       │ DESC таблицы/объекта под курсором                                                │  
"     │ \oc                                       │ COMMIT                                                                           │
"     │ \ob                                       │ ROLLBACK                                                                         │  
"     │ \oT                                       │ проверить подключение к Oracle                                                   │  
"     └───────────────────────────────────────────┴──────────────────────────────────────────────────────────────────────────────────┘  
"     В normal mode \or, \oR и \oe работают с SQL под курсором/в диапазоне, в visual — с выделением.
"     Команды без маппинга:
"     :LlamaOracleAsk ...
"     :LlamaOracleSchema [owner]
"     :LlamaOracleRun
"     :LlamaOracleRun!
"     :LlamaOracleExplain
"     :LlamaOracleDescribe TABLE
"     :LlamaOracleCommit
"     :LlamaOracleRollback
"     :LlamaOracleTest
"     По умолчанию запись запрещена. Для неё нужно:
"     LLAMA_ORACLE_ALLOW_WRITE=1
"     затем \oR / :LlamaOracleRun! и подтверждение y.
