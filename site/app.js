(function(){
  var btns=document.querySelectorAll('.lang button');
  function set(l){
    document.documentElement.lang=l;
    document.querySelectorAll('[data-'+l+']').forEach(function(e){e.textContent=e.getAttribute('data-'+l)});
    btns.forEach(function(b){b.setAttribute('aria-pressed',b.dataset.l===l)});
    try{localStorage.setItem('l',l)}catch(e){}
  }
  btns.forEach(function(b){b.onclick=function(){set(b.dataset.l)}});
  var s;try{s=localStorage.getItem('l')}catch(e){}
  set(s||((navigator.language||'').indexOf('id')===0?'id':'en'));
})();
