(function(root, factory){const api=factory();if(typeof module==='object')module.exports=api;else root.SukiOffline=api;})(globalThis, function(){
  const key='yiyo:suki:offline-demo:v1', idPattern=/^[0-9A-F]{12}$/;
  function createLedger(storage,idFactory){
    function read(){
      const raw=storage.getItem(key);
      if(raw===null) return {cards:{},orders:{}};
      const s=JSON.parse(raw);
      if(!s||!s.cards||Array.isArray(s.cards)||!s.orders||Array.isArray(s.orders))throw Error('The test records could not be opened.');
      return s;
    }
    const save=s=>storage.setItem(key,JSON.stringify(s));
    return {
      issue(){
        const s=read();
        for(let tries=0;tries<5;tries++){
          const id=idFactory();
          if(!idPattern.test(id))throw Error('Could not make a card code.');
          if(Object.hasOwn(s.cards,id))continue;
          s.cards[id]=0; save(s);return id;
        }
        throw Error('Could not make a distinct card code. Try again.');
      },
      find(id){if(!idPattern.test(id))return null;const s=read();return Object.hasOwn(s.cards,id)?{id,stamps:s.cards[id]}:null;},
      stamp(id,order){
        if(!/^[1-9][0-9]{0,11}$/.test(order))throw Error('Enter a valid pretend paid order number.');
        const s=read();
        if(!idPattern.test(id)||!Object.hasOwn(s.cards,id))throw Error('Find a card before adding a stamp.');
        if(Object.hasOwn(s.orders,order))throw Error('This order already earned a stamp.');
        s.orders[order]=id;s.cards[id]++;save(s);return s.cards[id];
      }
    };
  }
  return {createLedger};
});
