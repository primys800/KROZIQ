package com.godot.game;

import android.app.Activity;
import com.android.billingclient.api.BillingClient;
import com.android.billingclient.api.BillingClientStateListener;
import com.android.billingclient.api.BillingResult;
import com.android.billingclient.api.PendingPurchasesParams;
import com.android.billingclient.api.ProductDetails;
import com.android.billingclient.api.QueryProductDetailsParams;
import org.json.JSONObject;
import java.util.ArrayList;
import java.util.List;

// Phase 1: read-only product discovery. No checkout, consumption or grant calls.
public final class KroziqBilling {
    private static volatile String status="idle", details="{}", error="";
    private static BillingClient client;
    private static final String[] SKUS={"kro_pack_300","kro_pack_900","kro_pack_2000","kro_pack_4500"};
    public static String status(){return status;}
    public static String details(){return details;}
    public static String error(){return error;}
    private static void fail(String message){error=message;status="error";}
    public static synchronized boolean query(Activity activity){
        if(activity==null || activity.isFinishing() || status.equals("loading")) return false;
        status="loading";details="{}";error="";
        activity.runOnUiThread(()->{
            try {
                if(client!=null) client.endConnection();
                final BillingClient b=BillingClient.newBuilder(activity.getApplicationContext())
                    .setListener((result,purchases)->{})
                    .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
                    .build();
                client=b;
                b.startConnection(new BillingClientStateListener(){
                    @Override public void onBillingServiceDisconnected(){
                        if(client==b && status.equals("loading")) fail("Play Store disconnected");
                    }
                    @Override public void onBillingSetupFinished(BillingResult r){
                        if(client!=b || !status.equals("loading"))return;
                        if(r.getResponseCode()!=BillingClient.BillingResponseCode.OK){
                            fail(r.getResponseCode()+": "+r.getDebugMessage());return;
                        }
                        List<QueryProductDetailsParams.Product> products=new ArrayList<>();
                        for(String sku:SKUS) products.add(QueryProductDetailsParams.Product.newBuilder()
                          .setProductId(sku).setProductType(BillingClient.ProductType.INAPP).build());
                        b.queryProductDetailsAsync(QueryProductDetailsParams.newBuilder().setProductList(products).build(),(result,response)->{
                            if(client!=b || !status.equals("loading"))return;
                            if(result.getResponseCode()!=BillingClient.BillingResponseCode.OK){
                                fail(result.getResponseCode()+": "+result.getDebugMessage());return;
                            }
                            try{
                                JSONObject out=new JSONObject();
                                for(ProductDetails p:response.getProductDetailsList()){
                                    ProductDetails.OneTimePurchaseOfferDetails offer=p.getOneTimePurchaseOfferDetails();
                                    if(offer!=null)out.put(p.getProductId(),offer.getFormattedPrice());
                                }
                                details=out.toString();status="ready";
                            }catch(Exception e){fail("Catalog parsing failed");}
                        });
                    }
                });
            }catch(RuntimeException e){fail(e.getClass().getSimpleName());}
        });
        return true;
    }
    public static void close(Activity activity){
        if(activity!=null)activity.runOnUiThread(()->{
            if(client!=null){client.endConnection();client=null;}
            if(status.equals("loading"))status="idle";
        });
    }
}
