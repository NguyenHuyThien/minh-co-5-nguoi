package vn.edu.vhu.ltdd.marketadmin;

import android.os.Bundle;
import android.view.View;
import android.widget.AdapterView;
import android.widget.ArrayAdapter;
import android.widget.Spinner;

import androidx.appcompat.app.AppCompatActivity;
import androidx.appcompat.widget.Toolbar;
import androidx.fragment.app.Fragment;

import java.util.ArrayList;
import java.util.List;

import retrofit2.Call;
import retrofit2.Callback;
import retrofit2.Response;
import vn.edu.vhu.ltdd.marketadmin.api.ApiClient;
import vn.edu.vhu.ltdd.marketadmin.api.ApiModels;
import vn.edu.vhu.ltdd.marketadmin.model.MarketRepository;

public class MainActivity extends AppCompatActivity {

    private Toolbar toolbar;
    private Spinner spMainChonCho;
    private final List<ApiModels.Market> dsCho = new ArrayList<>();

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.activity_main);

        toolbar = findViewById(R.id.toolbar);
        setSupportActionBar(toolbar);

        toolbar.setNavigationOnClickListener(v -> getOnBackPressedDispatcher().onBackPressed());

        getSupportFragmentManager().addOnBackStackChangedListener(this::capNhatThanhTieuDe);

        thietLapSpinnerCho();

        if (savedInstanceState == null) {
            getSupportFragmentManager().beginTransaction()
                    .replace(R.id.fragment_container, new TrangChuFragment())
                    .commit();
            capNhatThanhTieuDe();
        }
    }

    public void moFragmentCon(Fragment fragment, String title) {
        getSupportFragmentManager().beginTransaction()
                .replace(R.id.fragment_container, fragment)
                .addToBackStack(title)
                .commit();
        if (getSupportActionBar() != null) {
            getSupportActionBar().setTitle(title);
        }
    }

    private void capNhatThanhTieuDe() {
        int count = getSupportFragmentManager().getBackStackEntryCount();
        boolean dangOManCon = count > 0;

        if (getSupportActionBar() != null) {
            getSupportActionBar().setDisplayHomeAsUpEnabled(dangOManCon);
            if (!dangOManCon) {
                getSupportActionBar().setTitle("Trang chủ quản lý chợ");
            } else {
                String title = getSupportFragmentManager().getBackStackEntryAt(count - 1).getName();
                if (title != null) {
                    getSupportActionBar().setTitle(title);
                }
            }
        }
    }

    private void thietLapSpinnerCho() {
        spMainChonCho = findViewById(R.id.spMainChonCho);
        if (spMainChonCho == null) return;

        String[] macDinh = {MarketRepository.currentMarketName};
        spMainChonCho.setAdapter(new ArrayAdapter<>(
                this,
                android.R.layout.simple_spinner_dropdown_item,
                macDinh
        ));

        ApiClient.get(this).getMarkets(null).enqueue(new Callback<ApiModels.ListResponse<ApiModels.Market>>() {
            @Override
            public void onResponse(Call<ApiModels.ListResponse<ApiModels.Market>> call,
                                   Response<ApiModels.ListResponse<ApiModels.Market>> response) {
                if (!response.isSuccessful() || response.body() == null
                        || response.body().data == null || response.body().data.isEmpty()) {
                    return;
                }

                dsCho.clear();
                dsCho.addAll(response.body().data);

                List<String> tenCho = new ArrayList<>();
                for (ApiModels.Market m : dsCho) {
                    tenCho.add(m.name != null && !m.name.isEmpty() ? m.name : ("Chợ #" + m.id));
                }

                spMainChonCho.setAdapter(new ArrayAdapter<>(
                        MainActivity.this,
                        android.R.layout.simple_spinner_dropdown_item,
                        tenCho
                ));

                spMainChonCho.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener() {
                    @Override
                    public void onItemSelected(AdapterView<?> parent, View view, int position, long id) {
                        ApiModels.Market chosen = dsCho.get(position);
                        MarketRepository.setCurrentMarket(chosen.id, tenCho.get(position));
                    }

                    @Override
                    public void onNothingSelected(AdapterView<?> parent) {}
                });

                ApiModels.Market first = dsCho.get(0);
                MarketRepository.setCurrentMarket(first.id, tenCho.get(0));
            }

            @Override
            public void onFailure(Call<ApiModels.ListResponse<ApiModels.Market>> call, Throwable t) {}
        });
    }
}